import MatterTesting
import Testing

@testable import Matter

private let fast = SessionParameters(idleInterval: .milliseconds(20), activeInterval: .milliseconds(20))

@Suite struct ReplayWindowTests {
    @Test func acceptsEachCounterOnce() {
        var window = ReplayWindow()
        let isNew = [100, 100, 102, 101, 101, 134, 102, 103, 103, 101, 200, 168, 167].map { window.accept($0) }
        #expect(isNew == [true, false, true, true, false, true, false, true, false, false, true, true, false])
    }

    @Test func unencryptedCountersMayRestart() {
        var window = ReplayWindow()
        let isNew = [
            window.accept(1000), window.accept(5), window.accept(5, isLenient: true), window.accept(5, isLenient: true),
        ]
        #expect(isNew == [true, false, true, false])
    }
}

@Suite struct MessageTests {
    @Test func headersRoundTrip() throws {
        // Given
        let header = MessageHeader(sessionID: 0x1234, counter: 7, source: 9, destination: .node(10))
        let message = Message(
            protocolID: 1, opcode: 2, exchangeID: 3, isFromInitiator: true, needsAcknowledgement: true,
            acknowledged: 4, payload: [5])

        // When
        var reader = ByteReader(header.encoded + [0xaa])
        let read = try #require(MessageHeader(&reader))

        // Then
        #expect(read == header)
        #expect(Array(reader.rest) == [0xaa])
        #expect(Message(message.encoded) == message)
    }

    @Test func damagedMessagesAreRefused() {
        let bytes = MessageHeader(sessionID: 1, counter: 7, source: 9, destination: .node(10)).encoded
        for count in 0..<bytes.count {
            var reader = ByteReader(Array(bytes[..<count]))
            #expect(MessageHeader(&reader) == nil)
        }
        #expect(Message([]) == nil)
        #expect(Message([0x02, 1, 1, 1, 1, 1, 1]) == nil)
    }
}

/// Two message layers and a way to open sessions between them.
private struct Pair {
    let network = InMemoryNetwork()
    let client: MessageLayer
    let server: MessageLayer
    let serverAddress = PeerAddress(host: "::1", port: 2)

    init() async {
        client = MessageLayer(transport: await network.transport(port: 1), parameters: fast)
        server = MessageLayer(transport: await network.transport(port: 2), parameters: fast)
        await client.start { _, _ in }
    }

    /// Answers handshakes, and echoes any other message.
    func serve(verifier: PasscodeVerifier? = nil, fabrics: [Fabric] = []) async {
        let server = server
        await server.start { exchange, message in
            if message.isSecureChannel(.pbkdfParamRequest), let verifier {
                _ = try? await PASE.respond(to: message.payload, exchange: exchange, verifier: verifier, on: server)
            } else if message.isSecureChannel(.sigma1) {
                _ = try? await CASE.respond(to: message.payload, exchange: exchange, fabrics: fabrics, on: server)
            } else {
                try? await server.send(exchange, protocolID: 1, opcode: 99, payload: message.payload)
            }
        }
    }

    func echo(_ payload: [UInt8], on session: UInt16) async throws -> [UInt8] {
        let exchange = await client.open(on: .secure(session))
        try await client.send(exchange, protocolID: 1, opcode: 1, payload: payload)
        let reply = try await client.receive(exchange, timeout: .seconds(5))
        await client.close(exchange)
        return reply.payload
    }
}

private func makeFabrics(tags: [UInt32] = []) throws -> (controller: Fabric, device: Fabric) {
    let rootKey = SigningKey()
    let name = [MatterCertificate.NameAttribute.root(1), .fabric(77)]
    let root = try MatterCertificate.issue(
        subject: name, publicKey: rootKey.publicKey, isAuthority: true, issuer: name, issuerKey: rootKey, notBefore: 0)
    func fabric(_ node: NodeID) throws -> Fabric {
        let key = SigningKey()
        let certificate = try MatterCertificate.issue(
            subject: [.node(node), .fabric(77)] + tags.map { .authenticatedTag($0) }, publicKey: key.publicKey,
            isAuthority: false, issuer: name, issuerKey: rootKey, notBefore: 0)
        return try Fabric(
            index: 1, root: root, intermediate: nil, certificate: certificate, key: key,
            epochKey: Array(1...16), vendorID: .test)
    }
    return (try fabric(100), try fabric(200))
}

@Suite(.serialized, .timeLimit(.minutes(1))) struct SessionTests {
    @Test func passcodeOpensASession() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))

        // When
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_021), on: pair.client)

        // Then
        #expect(try await pair.echo([1, 2, 3], on: session) == [1, 2, 3])
        let sent = await pair.network.log.last?.bytes ?? []
        #expect(!sent.isEmpty)
    }

    @Test func wrongPasscodeIsRefused() async throws {
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))
        await #expect(throws: CommissioningError.wrongPasscode) {
            try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_022), on: pair.client)
        }
    }

    @Test func certificatesOpenASession() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics(tags: [0xabcd_0002])
        await pair.serve(fabrics: [device])

        // When
        let session = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)

        // Then
        #expect(try await pair.echo([4, 5], on: session) == [4, 5])
        #expect(
            await pair.client.session(.secure(session))?.peer
                == .node(200, fabric: 1, authenticatedTags: [0xabcd_0002]))
    }

    @Test func anotherFabricOrNodeIsRefused() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        let (stranger, _) = try makeFabrics()
        await pair.serve(fabrics: [device])

        // Then
        await #expect(throws: ProtocolError.sessionRefused(code: 1)) {
            try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: stranger, on: pair.client)
        }
        await #expect(throws: ProtocolError.sessionRefused(code: 1)) {
            try await CASE.initiate(to: 201, at: pair.serverAddress, fabric: controller, on: pair.client)
        }
    }

    /// TC_SC_3_4: a resumption identifier goes with the proof that its sender knows the session.
    @Test func halfAResumptionIsRefused() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        await pair.serve(fabrics: [device])
        let random = randomBytes(32)
        let sigma1 = TLVValue.fields([
            1: .bytes(random), 2: .uint(1), 3: .bytes(controller.destinationID(node: 200, initiatorRandom: random)),
            4: .bytes(SigningKey().publicKey), 6: .bytes(randomBytes(16)),
        ])

        // When
        let exchange = await pair.client.openUnsecured(to: pair.serverAddress)
        try await pair.client.send(exchange, .sigma1, sigma1.encoded())

        // Then
        let answer = try await pair.client.expect(exchange, .statusReport, timeout: .seconds(5))
        #expect(StatusReport(answer) == .invalidParameter)
    }

    @Test func aKnownPeerResumes() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics(tags: [0xabcd_0002])
        await pair.serve(fabrics: [device])
        func connect() async throws -> UInt16 {
            try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        }
        var sessions = [try await connect()]
        #expect(await pair.network.handshake() == [.sigma1, .sigma2, .sigma3, .statusReport])

        // When: twice, as each resumption prepares the next
        for _ in 0..<2 {
            sessions.append(try await connect())
            #expect(await pair.network.handshake() == [.sigma1, .sigma2Resume, .statusReport])
            // The device remembers after the confirmation, which nothing answers.
            #expect(try await eventually { await pair.server.resumptions.count == 1 })
        }

        // Then
        for session in sessions { #expect(try await pair.echo([4, 5], on: session) == [4, 5]) }
        let opened = await [pair.client.session(.secure(sessions[0])), pair.client.session(.secure(sessions[2]))]
        #expect(opened[1]?.peer == .node(200, fabric: 1, authenticatedTags: [0xabcd_0002]))
        #expect(opened[0]?.attestationChallenge != opened[1]?.attestationChallenge)
        let served = try #require(opened[1]).peerID
        #expect(
            await pair.server.session(.secure(served))?.peer == .node(100, fabric: 1, authenticatedTags: [0xabcd_0002]))
        #expect(await pair.client.resumptions.count == 1)
        #expect(await pair.server.resumptions.count == 1)
    }

    /// The device forgot: it restarted, or had too many others to remember.
    @Test(arguments: [true, false]) func aForgottenPeerProvesItselfAgain(deviceForgets: Bool) async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        await pair.serve(fabrics: [device])
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        _ = await pair.network.handshake()

        // When
        await (deviceForgets ? pair.server : pair.client).keepResumptions(of: [])
        let session = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)

        // Then
        #expect(await pair.network.handshake() == [.sigma1, .sigma2, .sigma3, .statusReport])
        #expect(try await pair.echo([1], on: session) == [1])
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        #expect(await pair.network.handshake() == [.sigma1, .sigma2Resume, .statusReport])
    }

    /// A new certificate can give another name or fewer rights.
    @Test func aNewCertificateEndsResumption() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        let (_, other) = try makeFabrics()
        await pair.serve(fabrics: [device])
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)

        // Then
        #expect(await pair.client.resumption(with: 200, as: controller.certificate) != nil)
        #expect(await pair.client.resumption(with: 200, as: other.certificate) == nil)
        #expect(await pair.client.resumption(with: 201, as: controller.certificate) == nil)
        await pair.server.keepResumptions(of: [device])
        #expect(await pair.server.resumptions.count == 1)
        await pair.server.keepResumptions(of: [other])
        #expect(await pair.server.resumptions.isEmpty)
    }

    /// Sends a request to resume and returns the answer.
    private func request(
        _ record: Resumption, proof: [UInt8]?, random: [UInt8], from controller: Fabric, in pair: Pair
    ) async throws -> Message {
        let sigma1 = TLVValue.fields([
            1: .bytes(random), 2: .uint(1), 3: .bytes(controller.destinationID(node: 200, initiatorRandom: random)),
            4: .bytes(SigningKey().publicKey), 6: .bytes(record.id),
            7: .bytes(try proof ?? record.proof(.request, random: random, id: record.id)),
        ])
        let exchange = await pair.client.openUnsecured(to: pair.serverAddress)
        try await pair.client.send(exchange, .sigma1, sigma1.encoded())
        return try await pair.client.receive(exchange, timeout: .seconds(20))
    }

    @Test func aResumptionServesOnce() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        await pair.serve(fabrics: [device])
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        let record = try #require(await pair.client.resumptions.first)
        let random = randomBytes(32)

        // Then: whoever repeats the request gets the full handshake, which asks for a certificate
        let first = try await request(record, proof: nil, random: random, from: controller, in: pair)
        #expect(first.isSecureChannel(.sigma2Resume))
        let second = try await request(record, proof: nil, random: random, from: controller, in: pair)
        #expect(second.isSecureChannel(.sigma2))
    }

    @Test func aWrongProofDoesNotResume() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        await pair.serve(fabrics: [device])
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        let record = try #require(await pair.client.resumptions.first)
        let random = randomBytes(32)
        let proof = try record.proof(.request, random: random, id: record.id)

        // When: the proof of another request, one that is altered, and one of the wrong size
        let replayed = try await request(record, proof: proof, random: randomBytes(32), from: controller, in: pair)
        let altered = try await request(
            record, proof: [proof[0] ^ 1] + proof.dropFirst(), random: random, from: controller, in: pair)
        let short = try await request(
            record, proof: Array(proof.dropLast()), random: random, from: controller, in: pair)

        // Then
        #expect(replayed.isSecureChannel(.sigma2))
        #expect(altered.isSecureChannel(.sigma2))
        #expect(StatusReport(short.payload) == .invalidParameter)
        // Nor does it keep the real peer from resuming.
        _ = await pair.network.handshake()
        _ = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        #expect(await pair.network.handshake() == [.sigma1, .sigma2Resume, .statusReport])
    }

    @Test func anImpostorCannotAcceptAResumption() async throws {
        // Given
        let pair = await Pair()
        let (controller, device) = try makeFabrics()
        let server = pair.server
        await pair.client.remember(
            Resumption(
                id: randomBytes(16), secret: randomBytes(32), certificate: controller.certificate, node: 200,
                authenticatedTags: []))
        await server.start { exchange, message in
            guard (try? TLVValue(decoding: message.payload))?[6] != nil else {
                _ = try? await CASE.respond(to: message.payload, exchange: exchange, fabrics: [device], on: server)
                return
            }
            let answer = TLVValue.fields([1: .bytes(randomBytes(16)), 2: .bytes(randomBytes(16)), 3: .uint(1)])
            try? await server.send(exchange, .sigma2Resume, answer.encoded())
            _ = try? await server.receive(exchange, timeout: .seconds(5))
        }

        // Then
        await #expect(throws: ProtocolError.self) {
            try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        }
        // The next attempt is a full handshake.
        #expect(await pair.client.resumptions.isEmpty)
        let session = try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: controller, on: pair.client)
        #expect(await pair.client.isOpen(session))
    }

    @Test func theOldestResumptionIsForgottenFirst() async throws {
        // Given
        let pair = await Pair()
        let (controller, _) = try makeFabrics()
        func record(_ node: UInt64) -> Resumption {
            Resumption(
                id: randomBytes(16), secret: randomBytes(32), certificate: controller.certificate,
                node: NodeID(rawValue: node),
                authenticatedTags: [])
        }

        // When
        let count = UInt64(MessageLayer.maximumResumptions)
        for node in 1...count { await pair.client.remember(record(node)) }
        await pair.client.remember(record(1))
        await pair.client.remember(record(count + 1))

        // Then
        #expect(await pair.client.resumptions.count == Int(count))
        #expect(await pair.client.resumption(with: 1, as: controller.certificate) != nil)
        #expect(await pair.client.resumption(with: 2, as: controller.certificate) == nil)
    }

    @Test func lossesAndRepeatsGoUnnoticed() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_021), on: pair.client)
        await pair.network.setDelivery { $0 % 3 == 0 ? .lost : $0 % 3 == 1 ? .twice : .once }

        // Then
        for value in 0..<20 as Range<UInt8> { #expect(try await pair.echo([value], on: session) == [value]) }
    }

    @Test func aHandshakeSurvivesLosses() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))
        await pair.network.setDelivery { $0 % 4 == 1 ? .lost : .once }

        // Then
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_021), on: pair.client)
        #expect(try await pair.echo([1], on: session) == [1])
    }

    @Test func aSilentPeerTimesOut() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_021), on: pair.client)
        await pair.network.setDelivery { _ in .lost }

        // Then
        await #expect(throws: ProtocolError.timeout) { try await pair.echo([1], on: session) }
    }

    @Test func closingTellsThePeer() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: Passcode(20_202_021)))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: Passcode(20_202_021), on: pair.client)
        let peerID = try #require(await pair.client.session(.secure(session))).peerID
        #expect(await pair.server.isOpen(peerID))

        // When
        await pair.client.closeSession(session)

        // Then
        while await pair.server.isOpen(peerID) { try await Task.sleep(for: .milliseconds(5)) }
        await #expect(throws: ProtocolError.closed) { try await pair.echo([1], on: session) }
    }
}
