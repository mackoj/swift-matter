import MatterTesting
import Testing

@testable import Matter

extension MatterDevice {
    fileprivate func setFailSafeDeadline(_ deadline: ContinuousClock.Instant) { failSafe?.deadline = deadline }

    fileprivate var accessControlEntries: [TLVValue] {
        (try? values[Self.accessControlPath]?.elements()) ?? []
    }
}

/// What the SDK's certification scripts (`src/python_testing/TC_*.py`) found wrong. `Interop/run.sh certification` runs
/// the scripts themselves.
@Suite(.serialized, .timeLimit(.minutes(1))) struct ConformanceTests {
    private static let general: ClusterID = 0x0030
    private static let credentials: ClusterID = 0x003e
    private static let accessControlList = AccessControl.Attribute<[TLVValue]>(AccessControl.acl.id)

    /// A session opened with the setup code, before the device has a fabric.
    private func newcomer(_ home: Home) async throws -> (client: InteractionClient, controller: MatterController) {
        let controller = try await home.controller()
        let session = try await PASE.initiate(
            to: PeerAddress(host: "::1", port: 5540), passcode: Passcode(20_202_021), on: await controller.layer)
        return (InteractionClient(layer: await controller.layer, session: session), controller)
    }

    /// A session of a commissioned device's administrator.
    private func administrator(_ home: Home) async throws -> InteractionClient {
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        return InteractionClient(layer: await controller.layer, session: try await controller.connect(to: node.id))
    }

    private func path(_ cluster: ClusterID, _ command: CommandID) -> CommandPath {
        CommandPath(endpoint: 0, cluster: cluster, command: command)
    }

    /// TC_CGEN_2_2: a passcode session arms the fail-safe by itself.
    @Test func aNewcomerFindsTheFailSafeArmed() async throws {
        let home = Home()
        let device = try await home.device()
        let (client, controller) = try await newcomer(home)
        _ = try await client.invoke(
            path(Self.credentials, 0x0b), fields: .fields([0: .bytes(controller.authority.fabric.root.encoded)]),
            isTimed: false)
        guard case .pending(let root, _)? = await device.failSafe?.credentials else { throw MatterError.notFound }
        #expect(root == controller.authority.fabric.root)
    }

    /// TC_CGEN_2_4
    @Test func aFabricScopedCommandNeedsAFabric() async throws {
        let home = Home()
        _ = try await home.device()
        let (client, _) = try await newcomer(home)
        for command in [path(Self.general, 0x04), path(Self.credentials, 0x07), path(Self.credentials, 0x09)] {
            #expect(
                await status { _ = try await client.invoke(command, fields: .structure([]), isTimed: false) }
                    == .unsupportedAccess)
        }
    }

    /// TC_OPCREDS_3_1
    @Test func disarmingTheFailSafeIsAnswered() async throws {
        let home = Home()
        let device = try await home.device()
        let (client, _) = try await newcomer(home)
        let response = try await client.invoke(
            path(Self.general, 0x00), fields: .fields([0: .uint(0), 1: .uint(0)]), isTimed: false)
        #expect(response?[0] == .uint(0))
        #expect(await device.failSafe == nil)
    }

    @Test func theRootOfANewFabricIsListedOnce() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let (client, controller) = try await newcomer(home)
        var commissioning = Commissioning(client: client)

        // When
        try await commissioning.join(controller.authority, as: 42, policy: policy)

        // Then
        let roots = OperationalCredentials.trustedRootCertificates
        #expect(
            try await client.read([AttributePath(roots, endpoint: 0)])[0].value(as: [OctetString].self)
                == [OctetString(controller.authority.fabric.root.encoded)])
    }

    /// TC_OPCREDS_3_4
    @Test func aSigningRequestServesOnePurpose() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        _ = try await client.invoke(
            path(Self.general, 0x00), fields: .fields([0: .uint(60), 1: .uint(0)]), isTimed: false)
        _ = try await client.invoke(
            path(Self.credentials, 0x04), fields: .fields([0: .bytes(randomBytes(32)), 1: .bool(false)]),
            isTimed: false)
        #expect(
            await status {
                _ = try await client.invoke(
                    path(Self.credentials, 0x07), fields: .fields([0: .bytes([])]), isTimed: false)
            } == .constraintError)
    }

    /// Resumption would go on with what the old certificate said, and what the fail-safe undoes must not come back.
    @Test func anotherCertificateNeedsAFullHandshake() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        let client = InteractionClient(
            layer: await controller.layer, session: try await controller.connect(to: node.id))
        let old = try #require(await device.fabrics.first).certificate
        #expect(await device.layer.resumptions.map(\.certificate) == [old])

        // When
        _ = try await client.invoke(
            path(Self.general, 0x00), fields: .fields([0: .uint(60), 1: .uint(0)]), isTimed: false)
        _ = try await client.invoke(
            path(Self.credentials, 0x04), fields: .fields([0: .bytes(randomBytes(32)), 1: .bool(true)]),
            isTimed: false)
        guard case .pending(_, let key?)? = await device.failSafe?.credentials else { throw MatterError.notFound }
        let new = try controller.authority.issue(node: 43, publicKey: key.key.publicKey)
        let response = try await client.invoke(
            path(Self.credentials, 0x07), fields: .fields([0: .bytes(new.encoded)]), isTimed: false)

        // Then
        #expect(response?[0] == .uint(0))
        #expect(await device.fabrics.map(\.certificate) == [new])
        #expect(await device.layer.resumptions.isEmpty)

        // When
        let layer = await controller.layer
        _ = try await CASE.initiate(
            to: 43, at: PeerAddress(host: "::1", port: 5540), fabric: controller.authority.fabric, on: layer)
        #expect(await device.layer.resumptions.map(\.certificate) == [new])
        await device.expireFailSafe()

        // Then
        #expect(await device.fabrics.map(\.certificate) == [old])
        #expect(await device.layer.resumptions.isEmpty)
    }

    /// Any administrator can verify the vendor of a fabric (core specification, section 6.4.10).
    @Test func theVendorOfAFabricCanBeVerified() async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let device = try await home.device(storage: storage)
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        let session = try await controller.connect(to: node.id)
        let client = InteractionClient(layer: await controller.layer, session: session)
        typealias Statement = OperationalCredentials.SetVIDVerificationStatement
        typealias Request = OperationalCredentials.SignVIDVerificationRequest
        func set(_ statement: Statement) async -> InteractionStatus? {
            await status {
                _ = try await client.invoke(path(Self.credentials, 0x0c), fields: statement.tlv, isTimed: false)
            }
        }
        func sign(_ request: Request) async throws -> OperationalCredentials.SignVIDVerificationResponse {
            try .init(
                tlv: await client.invoke(path(Self.credentials, 0x0d), fields: request.tlv, isTimed: false) ?? .null)
        }
        let fabric = try #require(await device.fabrics.first)
        let challenge = randomBytes(32)
        let proof = [0x21] + randomBytes(84)

        // When
        #expect(await set(Statement(vendorID: 0x1234, vidVerificationStatement: OctetString(proof))) == .success)
        let response = try await sign(Request(fabricIndex: fabric.index, challenge: OctetString(challenge)))

        // Then
        var binding: [UInt8] = [1] + fabric.root.publicKey
        binding += fabric.fabricID.rawValue.bigEndianBytes + [0x12, 0x34]
        let keys = try #require(await client.layer.session(.secure(session)))
        var message: [UInt8] = [1] + challenge + keys.attestationChallenge
        message += [fabric.index.rawValue] + binding + proof
        #expect(response.fabricIndex == fabric.index && response.fabricBindingVersion == 1)
        #expect(
            SigningKey.isValid(
                signature: response.signature.bytes, of: message, by: fabric.certificate.publicKey))
        #expect(await device.fabrics.first?.vendorID == 0x1234)
        let saved = try #require(await device.fabrics.first)
        #expect(try Fabric(tlv: saved.tlv) == saved && saved.vendorStatement == proof)

        // Then: what is wrong is refused
        #expect(await set(Statement()) == .invalidCommand)
        #expect(await set(Statement(vendorID: 0)) == .constraintError)
        #expect(await set(Statement(vidVerificationStatement: OctetString([1]))) == .constraintError)
        #expect(
            await status { _ = try await sign(Request(fabricIndex: 9, challenge: OctetString(challenge))) }
                == .constraintError)
        #expect(
            await status { _ = try await sign(Request(fabricIndex: fabric.index, challenge: OctetString([1]))) }
                == .constraintError)

        // When: empty bytes remove it
        #expect(await set(Statement(vidVerificationStatement: OctetString([]))) == .success)
        #expect(await device.fabrics.first?.vendorStatement == nil)
    }

    /// TC_IDM_2_2
    @Test func everyClusterHasOnlyTheGlobalAttributesInCommon() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        #expect(
            await status { _ = try await client.read([AttributePath(endpoint: 1, attribute: 0)]) } == .invalidAction)
        #expect(try await client.read([AttributePath(endpoint: 1, attribute: .clusterRevision)]).count == 6)
    }

    /// TC_IDM_4_2
    @Test func aSubscriptionToNothingIsRefused() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        for path in [AttributePath(OnOff.onOff, endpoint: 2), AttributePath(endpoint: 1, attribute: 0)] {
            #expect(
                await status {
                    _ = try await client.subscribe(to: ReadRequest(paths: [path]), minInterval: 0, maxInterval: 60) {
                        _ in
                    }
                } == .invalidAction)
        }
    }

    /// TC_IDM_5_2
    @Test func aTimedCommandCanComeTooLate() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let client = try await administrator(home)
        let exchange = await client.layer.open(on: .secure(client.session))
        try await client.layer.sendTimedRequest(milliseconds: 50, on: exchange)
        _ = try await client.layer.expect(exchange, .statusResponse, timeout: .seconds(5))

        // When
        try await Task.sleep(for: .milliseconds(200))
        let command = CommandPath(endpoint: 1, cluster: OnOff.id, command: OnOff.On.id)
        try await client.layer.send(
            exchange, .invokeRequest, InvokeRequest(items: [.init(path: command)], isTimed: true).encoded)

        // Then
        #expect(
            await status { _ = try await client.layer.expect(exchange, .invokeResponse, timeout: .seconds(5)) }
                == .timeout)
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == false)
    }

    /// TC_ACL_2_4: groups can be given access, though never the administration.
    @Test func theAccessControlListTakesGroups() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        let path = AttributePath(Self.accessControlList, endpoint: 0)
        let own = try #require(try await client.read([path]).first).value(as: [TLVValue].self)
        func write(_ privilege: AccessPrivilege, _ group: NodeID) async -> InteractionStatus? {
            let entry = AccessControlEntry(fabric: 0, privilege: privilege, mode: 3, subjects: [group], targets: [])
            return await status { try await client.write(.array(own + [entry.tlv]), to: path) }
        }
        #expect(await write(.operate, 0x0101) == .success)
        #expect(await write(.administer, 0x0101) == .constraintError)
        #expect(await write(.operate, 0x1_0000) == .constraintError)
        #expect(await write(.operate, 0) == .constraintError)
    }

    /// TC_I_2_4: a written time counts down like a commanded one, and only its start and its end are reported.
    @Test func writingTheIdentifyTimeCountsDown() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        var times = light.values(of: Identify.identifyTime, endpoint: 1).makeAsyncIterator()
        #expect(try await times.next() == .seconds(0))

        // When
        try await light.write(Identify.identifyTime, .seconds(2), endpoint: 1)

        // Then
        #expect(try await times.next() == .seconds(2))
        #expect(try await times.next() == .seconds(0))
    }

    /// TC_OPCREDS_3_4
    @Test func revokingTheWindowIsAnswered() async throws {
        let home = Home()
        let device = try await home.device()
        let (client, _) = try await newcomer(home)
        #expect(
            await status { _ = try await client.invoke(path(0x003c, 0x02), fields: .structure([]), isTimed: true) }
                == .success)
        #expect(await device.failSafe == nil)
    }

    /// TC_CADMIN_1_15
    @Test func leavingAFabricEndsTheSession() async throws {
        let home = Home()
        let device = try await home.device()
        let client = try await administrator(home)
        let session = try #require(await client.layer.session(.secure(client.session))).peerID
        #expect(await device.layer.isOpen(session))
        let response = try await client.invoke(
            path(Self.credentials, 0x0a), fields: .fields([0: .uint(1)]), isTimed: false)
        #expect(response?[0] == .uint(0))
        // The acknowledgement of the answer may take 200 ms.
        try await Task.sleep(for: .milliseconds(400))
        #expect(await device.layer.isOpen(session) == false)
    }

    /// TC_CADMIN_1_25: the window outlives the fabric that opened it.
    @Test func theWindowForgetsAFabricThatLeft() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let verifier = try PasscodeVerifier(passcode: Passcode(20_202_021), salt: randomBytes(16), iterations: 1000)
        _ = try await administrator(home)
        await device.openWindow(
            verifier: verifier, discriminator: try Discriminator(1), opener: (fabric: 1, vendor: 0xfff1),
            for: .seconds(60))

        // When
        try await device.removeFabric(1, keeping: nil)

        // Then
        #expect(await device.window != nil)
        #expect(await device.window?.opener != nil)
        #expect(await device.window?.opener?.fabric == nil)
    }

    /// TC_CGEN_2_4
    @Test func anUnknownLocationIsOutOfRange() async throws {
        let home = Home()
        _ = try await home.device()
        let (client, _) = try await newcomer(home)
        let response = try await client.invoke(
            path(Self.general, 0x02), fields: .fields([0: .uint(3), 1: .string("XX"), 2: .uint(0)]), isTimed: false)
        #expect(response?[0] == .uint(1))
    }

    /// TC_ACL_2_4
    @Test func accessIsGivenToRealTargetsOnly() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        let path = AttributePath(Self.accessControlList, endpoint: 0)
        let own = try #require(try await client.read([path]).first).value(as: [TLVValue].self)
        func write(_ target: AccessControlEntry.Target) async -> InteractionStatus? {
            let entry = AccessControlEntry(fabric: 0, privilege: .view, mode: 2, subjects: [], targets: [target])
            return await status { try await client.write(.array(own + [entry.tlv]), to: path) }
        }
        #expect(await write(.init(cluster: 0xffff_ffff)) == .constraintError)
        #expect(await write(.init(cluster: 0x8000)) == .constraintError)
        #expect(await write(.init(endpoint: 0xffff)) == .constraintError)
        #expect(await write(.init(deviceType: 0xffff_ffff)) == .constraintError)
        #expect(await write(.init(cluster: 0xfff1_fc00)) == .success)
        #expect(await write(.init(deviceType: 0x0100)) == .success)
    }

    /// TC_ACE_2_2: the only way to the device stays open.
    @Test func theNetworkInterfaceStaysEnabled() async throws {
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        let path = AttributePath(endpoint: 0, cluster: 0x0031, attribute: 0x0004)
        #expect(await status { try await client.write(.bool(true), to: path) } == .success)
        #expect(await status { try await client.write(.bool(false), to: path) } == .invalidAction)
    }

    /// TC_CGEN_2_2: what the fail-safe undoes does not bring back an administrator that was removed.
    @Test func aRemovedFabricStaysRemoved() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let client = try await administrator(home)
        let arm = path(Self.general, 0x00)
        _ = try await client.invoke(arm, fields: .fields([0: .uint(60), 1: .uint(0)]), isTimed: false)

        // When
        try await device.removeFabric(1, keeping: .secure(0))
        await device.expireFailSafe()

        // Then
        #expect(await device.fabrics.isEmpty)
        #expect(await device.groupKeySets.isEmpty)
        #expect(await device.accessControlEntries.isEmpty)
    }

    /// TC_CGEN_2_2: arming the fail-safe again does not hold it beyond MaxCumulativeFailsafeSeconds.
    @Test func theFailSafeEndsInTheEnd() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let client = try await administrator(home)
        let arm = path(Self.general, 0x00)
        _ = try await client.invoke(arm, fields: .fields([0: .uint(60), 1: .uint(0)]), isTimed: false)
        await device.setFailSafeDeadline(.now + .milliseconds(100))

        // When
        _ = try await client.invoke(arm, fields: .fields([0: .uint(60), 1: .uint(0)]), isTimed: false)
        try await Task.sleep(for: .milliseconds(300))

        // Then
        #expect(await device.failSafe == nil)
    }

    /// TC_IDM_4_3: a subscription may have events only, even to a cluster that had none yet.
    @Test(arguments: [
        (TLVValue.list([]), true), (.list([TLVElement(tag: .context(2), value: .uint(0x0028))]), true),
        (.list([TLVElement(tag: .context(2), value: .uint(0x7000))]), false),
        (.list([TLVElement(tag: .context(2), value: .uint(0x0028)), .init(tag: .context(3), value: .uint(9))]), false),
    ]) func eventsCanBeSubscribedTo(_ events: TLVValue, isAccepted: Bool) async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        let exchange = await client.layer.open(on: .secure(client.session))

        // When
        let request = TLVValue.fields([
            0: .bool(true), 1: .uint(0), 2: .uint(60), 4: .array([events]), 7: .bool(true), 0xff: .uint(12),
        ])
        try await client.layer.send(exchange, .subscribeRequest, request.encoded())

        // Then
        let status = await status {
            _ = try await client.layer.expect(exchange, .reportData, timeout: .seconds(5))
        }
        #expect(status == (isAccepted ? .success : .invalidAction))
    }

    /// TC_CADMIN_1_15: an index is not given again at once, even after a restart.
    @Test func aNewFabricGetsANewIndex() async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let device = try await home.device(storage: storage)
        _ = try await administrator(home)
        try await device.removeFabric(1, keeping: nil)
        await device.stop()

        // When
        let restarted = try await home.device(port: 5541, storage: storage)
        _ = try await home.controller(port: 2).commission(code: try code(), attestation: policy)

        // Then
        #expect(await restarted.fabrics.map(\.index) == [2])
    }

    /// TC_ACL_2_6: the SDK's clients take the answers about one list together, and know them by the list index.
    @Test func anAnswerAboutAnItemOfAListSaysSo() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let client = try await administrator(home)
        let exchange = await client.layer.open(on: .secure(client.session))
        let list = AttributePath(Self.accessControlList, endpoint: 0)
        let administrators = try await client.read([list])[0].value(as: [TLVValue].self)

        // When
        let request = WriteRequest(items: [
            .init(path: list, value: .array(administrators)), .init(path: list, appends: true, value: .fields([:])),
        ])
        try await client.layer.send(exchange, .writeRequest, request.encoded)

        // Then
        let response = try await client.layer.expect(exchange, .writeResponse, timeout: .seconds(5)).payload
        let statuses = try TLVValue(decoding: response).field(0).elements()
        #expect(try statuses.map { try $0.field(0)[5] } == [nil, .null])
        #expect(try statuses.map { try $0.field(1)[0] } == [.uint(0), .uint(0x87)])
    }
}
