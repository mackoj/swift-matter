import MatterTestCredentials
import MatterTesting
import Testing

@testable import Matter

private let fast = SessionParameters(idleInterval: .milliseconds(20), activeInterval: .milliseconds(20))
let policy = MatterTestCredentials.attestationPolicy

private enum GeneralDiagnostics: Cluster {
    static let id: ClusterID = 0x0033
    static let rebootCount = Attribute<UInt16>(0x0001)
}

/// A home in one process.
struct Home {
    let network = InMemoryNetwork()
    private let keeper = Keeper()

    static func configuration() throws -> DeviceConfiguration {
        var configuration = try DeviceConfiguration(
            vendorID: 0xfff1, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "1234",
            uniqueID: "a1b2", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
        configuration.sessionParameters = fast
        return configuration
    }

    func device(
        port: UInt16 = 5540, endpoints: [DeviceEndpoint] = [.dimmableLight(id: 1), .temperatureSensor(id: 2)],
        storage: InMemoryStorage = InMemoryStorage(), savesEventLog: Bool = false
    ) async throws -> MatterDevice {
        var configuration = try Self.configuration()
        configuration.savesEventLog = savesEventLog
        let device = try await MatterDevice(
            configuration: configuration, endpoints: endpoints,
            attestation: MatterTestCredentials.deviceAttestation(), transport: await network.transport(port: port),
            discovery: network.discovery, storage: storage)
        try await device.start()
        await keeper.keep(device)
        return device
    }

    func controller(port: UInt16 = 1) async throws -> MatterController {
        let controller = MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: await network.transport(port: port),
            discovery: network.discovery, sessionParameters: fast)
        await controller.start()
        return controller
    }
}

func code() throws -> String { try Home.configuration().setupPayload.manualCode }

func status(_ body: () async throws -> Void) async -> InteractionStatus? {
    do {
        try await body()
        return .success
    } catch NodeError.refused(let status, _) { return status } catch MatterError.status(let status, _) {
        return status
    } catch { return nil }
}

@Suite(.serialized, .timeLimit(.minutes(2))) struct EndToEndTests {
    @Test func aCommissionedDeviceAnswers() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()

        // When
        let light = try await controller.commission(code: try code(), as: 42, attestation: policy)

        // Then
        #expect(try await light.read(OnOff.onOff, endpoint: 1) == false)
        try await light.invoke(OnOff.Toggle(), endpoint: 1)
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        try await light.invoke(LevelControl.MoveToLevelWithOnOff(level: 100), endpoint: 1)
        #expect(try await light.read(LevelControl.currentLevel, endpoint: 1) == 100)
        #expect(try await light.read(TemperatureMeasurement.measuredValue, endpoint: 2) == nil)
        #expect(try await light.read(Descriptor.parts, endpoint: 0) == [1, 2])
        #expect(await device.fabricIDs == [controller.authority.fabric.fabricID])

        // The window is closed: only the operational name is left.
        #expect(
            await home.network.discovery.all
                == [.operational(compressedFabricID: controller.authority.fabric.compressedID, nodeID: 42)])
    }

    @Test func aCommandTooLargeForAMessageIsRefused() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)

        // When
        let fields = TLVValue.fields([0: .bytes([UInt8](repeating: 0, count: 70_000))])

        // Then
        await #expect(throws: NodeError.tooLarge) {
            try await light.invoke(CommandPath(endpoint: 1, cluster: OnOff.id, command: 0x00), fields: fields)
        }
        #expect(try await light.read(OnOff.onOff, endpoint: 1) == false)
    }

    @Test func commissioningSurvivesLosses() async throws {
        let home = Home()
        _ = try await home.device()
        let controller = try await home.controller()
        await home.network.setDelivery { $0 % 7 == 3 ? .lost : $0 % 5 == 1 ? .twice : .once }
        let light = try await controller.commission(code: try code(), attestation: policy)
        #expect(try await light.read(BasicInformation.productName, endpoint: 0) == "Lamp")
    }

    @Test func everythingReadsAcrossSeveralMessages() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)

        // When
        let reports = try await light.read([AttributePath()])

        // Then
        #expect(reports.allSatisfy { (try? $0.result.get()) != nil })
        #expect(Set(reports.map(\.path)).count == reports.count)
        #expect(Set(reports.compactMap(\.path.endpoint)) == [0, 1, 2])
        for report in reports where report.path.attribute == .attributeList {
            let listed = try [AttributeID](tlv: report.result.get())
            let read = reports.filter {
                $0.path.endpoint == report.path.endpoint && $0.path.cluster == report.path.cluster
            }.compactMap(\.path.attribute)
            #expect(listed.sorted() == read.sorted())
        }
        #expect(await home.network.log.allSatisfy { $0.bytes.count <= 1232 })
    }

    @Test func changesReachSubscribersAndTheApp() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        var remote = light.values(of: TemperatureMeasurement.measuredValue, endpoint: 2).makeAsyncIterator()
        #expect(try await remote.next() == .some(nil))
        var local = await device.values(of: OnOff.onOff, endpoint: 1).makeAsyncIterator()
        #expect(await local.next() == false)

        // When
        try await device.set(TemperatureMeasurement.measuredValue, to: .celsius(21.5), endpoint: 2)
        try await light.invoke(OnOff.On(), endpoint: 1)

        // Then
        #expect(try await remote.next() == .celsius(21.5))
        #expect(await local.next() == true)
    }

    @Test func changesInQuickSuccessionAreReported() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        var remote = light.values(of: TemperatureMeasurement.measuredValue, endpoint: 2).makeAsyncIterator()
        _ = try await remote.next()

        // When
        let changes = Task {
            for value in 1...Int16.max {
                try await device.set(
                    TemperatureMeasurement.measuredValue, to: Temperature(rawValue: value), endpoint: 2)
                try await Task.sleep(for: .milliseconds(2))
            }
        }
        let giveUp = Task {
            try await Task.sleep(for: .seconds(2))
            changes.cancel()
        }

        // Then
        #expect(try await remote.next() != nil)
        #expect(!changes.isCancelled)
        giveUp.cancel()
        changes.cancel()
    }

    @Test func aChangeAsAReportStartsKeepsTheSubscription() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        var remote = light.values(of: TemperatureMeasurement.measuredValue, endpoint: 2).makeAsyncIterator()
        _ = try await remote.next()
        let subscriptions = await Set(device.subscriptions.keys)

        // When
        for value in 1...80 as ClosedRange<Int16> {
            try await device.set(TemperatureMeasurement.measuredValue, to: Temperature(rawValue: value), endpoint: 2)
            // A report starts 10 ms after a change.
            let start = ContinuousClock.now + .milliseconds(10)
            try await Task.sleep(for: .milliseconds(9))
            while .now < start + .milliseconds(3) {
                try await device.set(
                    TemperatureMeasurement.measuredValue, to: Temperature(rawValue: .random(in: 100...20_000)),
                    endpoint: 2)
            }
        }

        // Then
        #expect(await Set(device.subscriptions.keys) == subscriptions)
    }

    @Test func aRestartedDeviceKeepsItsPlace() async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let first = try await home.device(storage: storage)
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        try await light.write(BasicInformation.nodeLabel, "Kitchen", endpoint: 0)
        await first.stop()

        // When
        let second = try await home.device(storage: storage)

        // Then
        #expect(await second.fabricIDs.count == 1)
        #expect(try await light.read(BasicInformation.nodeLabel, endpoint: 0) == "Kitchen")
        #expect(try await light.read(GeneralDiagnostics.rebootCount, endpoint: 0) == 2)
    }

    @Test func aSecondControllerIsLetInByTheFirst() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let first = try await home.controller().commission(code: try code(), attestation: policy)
        let other = try await home.controller(port: 2)

        // When
        let payload = try await first.openCommissioningWindow()
        let second = try await other.commission(payload, attestation: policy)

        // Then
        try await second.invoke(OnOff.On(), endpoint: 1)
        #expect(try await first.read(OnOff.onOff, endpoint: 1) == true)
        // Each sees its own fabric only.
        #expect(try await second.read(OperationalCredentials.Attribute<[TLVValue]>(0x0001), endpoint: 0).count == 1)
        #expect(try await second.read(AccessControl.list, endpoint: 0).count == 1)

        // When
        try await first.remove()

        // Then
        #expect(await device.fabricIDs == [other.authority.fabric.fabricID])
        #expect(try await second.read(OnOff.onOff, endpoint: 1) == true)
    }

    @Test func aControllerComesBackWithoutAFullHandshake() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()
        let light = try await controller.commission(code: try code(), attestation: policy)
        let other = try await home.controller(port: 2)
        _ = try await other.commission(try await light.openCommissioningWindow(), attestation: policy)
        let session = try await controller.connect(to: light.id)
        #expect(await device.layer.resumptions.count == 2)
        _ = await home.network.handshake()

        // When
        await controller.drop(session, of: light.id)

        // Then
        #expect(try await light.read(OnOff.onOff, endpoint: 1) == false)
        #expect(await home.network.handshake() == [.sigma1, .sigma2Resume, .statusReport])
        // The device remembers once the confirmation is there, which the answer to the read can overtake.
        #expect(try await eventually { await device.layer.resumptions.count == 2 })

        // When
        try await light.remove()

        // Then
        let own = await device.fabrics.map(\.certificate)
        #expect(await device.layer.resumptions.map(\.certificate) == own)
        #expect(own.count == 1)
    }

    @Test func refusalsAreExplained() async throws {
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)

        #expect(await status { _ = try await light.read(OnOff.onOff, endpoint: 9) } == .unsupportedEndpoint)
        #expect(await status { _ = try await light.read(OnOff.onOff, endpoint: 2) } == .unsupportedCluster)
        #expect(await status { try await light.write(OnOff.onOff, true, endpoint: 1) } == .unsupportedWrite)
        #expect(await status { try await light.invoke(OnOff.On(), endpoint: 2) } == .unsupportedCluster)
        #expect(
            await status { try await light.write(BasicInformation.location, "FRA", endpoint: 0) } == .constraintError)
        let window = CommandPath(endpoint: 0, cluster: 0x003c, command: 0x02)
        #expect(
            await status { _ = try await light.invoke(window, fields: .structure([])) } == .needsTimedInteraction)
        // No window is open.
        await #expect(throws: NodeError.refused(.failure, clusterCode: 4)) {
            try await light.invoke(window, fields: .structure([]), isTimed: true)
        }
    }

    @Test func accessControlLimitsAController() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let controller = try await home.controller()
        let light = try await controller.commission(code: try code(), attestation: policy)
        let list = AccessControl.list
        let me = controller.authority.fabric.nodeID
        func entry(_ privilege: AccessPrivilege, _ targets: [AccessControlEntry.Target]) -> TLVValue {
            AccessControlEntry(fabric: 0, privilege: privilege, mode: 2, subjects: [me], targets: targets).tlv
        }

        // When
        try await light.write(
            list, [entry(.administer, [.init(cluster: 0x001f)]), entry(.view, [.init(endpoint: 1)])], endpoint: 0)

        // Then
        #expect(try await light.read(list, endpoint: 0).count == 2)
        #expect(try await light.read(OnOff.onOff, endpoint: 1) == false)
        #expect(await status { try await light.invoke(OnOff.On(), endpoint: 1) } == .unsupportedAccess)
        #expect(
            await status { _ = try await light.read(BasicInformation.nodeLabel, endpoint: 0) } == .unsupportedAccess)
        // A wildcard leaves out what is not allowed.
        #expect(Set(try await light.read([AttributePath()]).compactMap(\.path.endpoint)) == [0, 1])
    }

    @Test func aFailedCommissioningLeavesNoTrace() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()

        // When
        let distrustful = AttestationPolicy(trustedAuthorities: [], declarationSigners: [])
        await #expect(
            throws: CommissioningError.notGenuine("no trusted authority signed the intermediate certificate")
        ) { try await controller.commission(code: try code(), attestation: distrustful) }

        // Then
        #expect(await device.fabricIDs.isEmpty)
        _ = try await controller.commission(code: try code(), attestation: policy)
        #expect(await device.fabricIDs.count == 1)
    }

    @Test func theFactoryResetDeviceCanJoinAgain() async throws {
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()
        _ = try await controller.commission(code: try code(), attestation: policy)
        try await device.factoryReset()
        #expect(await device.fabricIDs.isEmpty)
        let light = try await controller.commission(code: try code(), attestation: policy)
        #expect(try await light.read(OnOff.onOff, endpoint: 1) == false)
    }

    /// The SDK reads a zero start as the year 9999 and refuses the signature.
    @Test func certificatesHaveAStart() throws {
        let fabric = try FabricAuthority(vendorID: .test).fabric
        #expect(fabric.root.notBefore != nil && fabric.certificate.notBefore != nil)
        let date = Array("210101000000Z".utf8)
        let body = fabric.root.toBeSigned
        #expect(body.indices.contains { body[$0...].starts(with: date) })
    }

    @Test func theAuthorityIsRestoredFromItsBytes() throws {
        let authority = try FabricAuthority(vendorID: .test)
        #expect(try FabricAuthority(decoding: authority.encoded()) == authority)
        #expect(throws: MatterError.invalidState) { try FabricAuthority(decoding: [1, 2, 3]) }
    }
}
