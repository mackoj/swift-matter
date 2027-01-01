import Testing

@testable import Matter

private let fast = SessionParameters(idleInterval: 20, activeInterval: 20)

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
    let network = LoopbackNetwork()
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
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))

        // When
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_021, on: pair.client)

        // Then
        #expect(try await pair.echo([1, 2, 3], on: session) == [1, 2, 3])
        let sent = await pair.network.log.last?.bytes ?? []
        #expect(!sent.isEmpty)
    }

    @Test func wrongPasscodeIsRefused() async throws {
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))
        await #expect(throws: MatterError.wrongPasscode) {
            try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_022, on: pair.client)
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
        await #expect(throws: MatterError.sessionRefused(code: 1)) {
            try await CASE.initiate(to: 200, at: pair.serverAddress, fabric: stranger, on: pair.client)
        }
        await #expect(throws: MatterError.sessionRefused(code: 1)) {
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

    @Test func lossesAndRepeatsGoUnnoticed() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_021, on: pair.client)
        await pair.network.setFault { $0 % 3 == 0 ? .lost : $0 % 3 == 1 ? .twice : .once }

        // Then
        for value in 0..<20 as Range<UInt8> { #expect(try await pair.echo([value], on: session) == [value]) }
    }

    @Test func aHandshakeSurvivesLosses() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))
        await pair.network.setFault { $0 % 4 == 1 ? .lost : .once }

        // Then
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_021, on: pair.client)
        #expect(try await pair.echo([1], on: session) == [1])
    }

    @Test func aSilentPeerTimesOut() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_021, on: pair.client)
        await pair.network.setFault { _ in .lost }

        // Then
        await #expect(throws: MatterError.timeout) { try await pair.echo([1], on: session) }
    }

    @Test func closingTellsThePeer() async throws {
        // Given
        let pair = await Pair()
        await pair.serve(verifier: try PasscodeVerifier(passcode: 20_202_021))
        let session = try await PASE.initiate(to: pair.serverAddress, passcode: 20_202_021, on: pair.client)
        let peerID = try #require(await pair.client.session(.secure(session))).peerID
        #expect(await pair.server.isOpen(peerID))

        // When
        await pair.client.closeSession(session)

        // Then
        while await pair.server.isOpen(peerID) { try await Task.sleep(for: .milliseconds(5)) }
        await #expect(throws: MatterError.closed) { try await pair.echo([1], on: session) }
    }
}
