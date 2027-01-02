import Matter
import MatterClusters
import MatterNIO
import MatterTestCredentials
import MatterTesting
import Testing

@MainActor private final class Row {
    var isGreyedOut = false
}

private func nameWhatADeviceHas(endpoint: NodeEndpoint) {
    print(endpoint.deviceTypes.compactMap(\.id.name))  // Dimmable Light
    print(endpoint.tags.compactMap(\.name))  // Left, Kitchen
    print(OnOff.id.name ?? "?", AttributeID.featureMap.name(in: OnOff.id) ?? "?")  // On/Off, Feature Map
}

private func exploreADevice(light: MatterNode) async throws {
    for endpoint in try await light.readEndpoints() {
        print("endpoint", endpoint.id, "is", endpoint.deviceTypes.map(\.id), "and is in", endpoint.parent ?? 0)
        if let features = endpoint.features(of: LevelControl.self), features.contains(.lighting) { print("it dims") }
    }

    let reports = try await light.read([
        .attribute(OnOff.onOff, endpoint: 1), .attribute(LevelControl.currentLevel, endpoint: 1),
    ])
    let level = try reports.value(of: LevelControl.currentLevel, endpoint: 1)
    print(level as Any)
}

@MainActor private func showALostLight(light: MatterNode, row: Row) async {
    for await presence in light.presence() {
        switch presence {
        case .reachable: row.isGreyedOut = false
        case .unreachable: row.isGreyedOut = true
        @unknown default: break
        }
    }
}

private func addADevice(
    code: String, controller: MatterController, policy: AttestationPolicy, show: (String) -> Void
) async -> MatterNode? {
    do {
        return try await controller.commission(code: code, attestation: policy)
    } catch {
        switch error {
        case .invalidCode(.wrongDigit): show("A digit is wrong: check the code.")
        case .invalidCode: show("This isn't a Matter code.")
        case .noDeviceFound: show("No device with this code is waiting. Turn it on, or reset it.")
        case .wrongPasscode: show("The code is that of another device.")
        case .notGenuine: show("This device can't prove that it is genuine.")
        case .alreadyAdded: show("This device is in your home already.")
        case .tooManyFabrics: show("This device is in too many homes: remove it from one.")
        case .busy, .noAnswer: show("The device doesn't answer. Try again.")
        default: show("The device could not be added (\(error)).")
        }
    }
    return nil
}

/// The README's snippets. They compile here; those that need a network don't run.
private func controlADevice(policy: AttestationPolicy) async throws {
    let authority = try FabricAuthority(vendorID: .test)

    let controller = await MatterController(
        authority: authority, transport: try await UDPTransport(), discovery: try await MulticastDiscovery())

    let light = try await controller.commission(code: "34970112332", attestation: policy)

    try await light.invoke(OnOff.Toggle(), endpoint: 1)
    let isOn = try await light.read(OnOff.onOff, endpoint: 1)
    print(isOn)

    for try await isOn in light.values(of: OnOff.onOff, endpoint: 1) {
        print("the light is", isOn ? "on" : "off")
    }

    for try await start in light.events(of: BasicInformation.StartUp.self, endpoint: 0) {
        print("the light started, with version", start.softwareVersion)
    }
}

private func controlAHome(
    lock: MatterNode, thermostat: MatterNode, television: MatterNode, washer: MatterNode, station: MatterNode
) async throws {
    try await lock.invoke(DoorLock.UnlockDoor(pinCode: OctetString(Array("135790".utf8))), endpoint: 1)

    try await thermostat.write(Thermostat.systemMode, .heat, endpoint: 1)
    try await thermostat.write(Thermostat.occupiedHeatingSetpoint, .celsius(20.5), endpoint: 1)

    try await television.invoke(MediaPlayback.Pause(), endpoint: 1)
    try await television.invoke(KeypadInput.SendKey(keyCode: .volumeDown), endpoint: 1)

    let power = try await washer.read(ElectricalPowerMeasurement.activePower, endpoint: 1)
    print(power?.watts ?? 0, "W")

    try await station.invoke(
        EnergyEvse.EnableCharging(minimumChargeCurrent: .amperes(6), maximumChargeCurrent: .amperes(16)), endpoint: 1)

    func modeName<C: ModeCluster>(_ cluster: C.Type, of node: MatterNode) async throws -> String? {
        let current = try await node.read(C.currentMode, endpoint: 1)
        return try await node.read(C.supportedModes, endpoint: 1).first { $0.mode == current }?.label
    }

    let program = try await modeName(LaundryWasherMode.self, of: washer)
    print(program ?? "")
}

private func commandAGroup(
    controller: MatterController, storage: any MatterStorage, light: MatterNode, plug: MatterNode
) async throws {
    let groups = try await MatterGroups(controller: controller, storage: storage)
    let kitchen = try await groups.create(name: "Kitchen")
    try await groups.add(light, endpoint: 1, to: kitchen)
    try await groups.add(plug, endpoint: 1, to: kitchen)

    try await groups.invoke(OnOff.On(), on: kitchen)
}

private struct Lamp {
    var isOn = false

    func show(hue: UInt8, saturation: UInt8) {}
    func show(x: UInt16, y: UInt16) {}
    func show(mireds: UInt16) {}
}

private func beADevice(storage: any MatterStorage) async throws {
    var lamp = Lamp()
    let configuration = try DeviceConfiguration(
        vendorID: .test, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "0001",
        uniqueID: "5b1f0c", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))

    let device = try await MatterDevice(
        configuration: configuration, endpoints: [.onOffLight(id: 1), .temperatureSensor(id: 2)],
        attestation: MatterTestCredentials.deviceAttestation(),
        transport: UDPTransport(port: UDPTransport.matterPort), discovery: MulticastDiscovery(), storage: storage)
    print("Scan or type:", configuration.setupPayload.qrCode ?? "", configuration.setupPayload.manualCode)

    try await device.set(TemperatureMeasurement.measuredValue, to: .celsius(21.5), endpoint: 2)

    for await isOn in await device.values(of: OnOff.onOff, endpoint: 1) {
        lamp.isOn = isOn
    }
}

private func beAColorLight(device: MatterDevice, lamp: Lamp) async throws {
    for await color in await device.colors(endpoint: 1) {
        switch color {
        case .hue(let hue, let saturation): lamp.show(hue: hue, saturation: saturation)
        case .xy(let x, let y): lamp.show(x: x, y: y)
        case .temperature(let mireds): lamp.show(mireds: mireds)
        }
    }

    try await device.setColor(.temperature(mireds: 370), endpoint: 1)
}

private enum Fan: Cluster {
    static let id: ClusterID = 0xfff1_fc00
    static let speed = Attribute<UInt8>(0x0000)

    struct Features: ClusterFeatures {
        let rawValue: UInt32
        static let multiSpeed = Self(rawValue: 1 << 0)
    }

    struct Boost: FieldlessCommand {
        typealias Cluster = Fan
        static let id: CommandID = 0x00
    }

    struct Jammed: ClusterEvent {
        typealias Cluster = Fan
        static let id: EventID = 0x00
        static let priority = EventPriority.critical
        var speed: UInt8

        init(speed: UInt8) { self.speed = speed }
        var tlv: TLVValue { .fields([0: speed.tlv]) }
        init(tlv: TLVValue) throws(TLVError) { speed = try tlv.field(0).unsigned() }
    }
}

private struct NoStorage: MatterStorage {
    func load() -> [UInt8]? { nil }
    func save(_ bytes: [UInt8]) {}
}

private struct NoDiscovery: MatterDiscovery {
    func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) {}
    func commissionableNodes() -> AsyncStream<CommissionableNode> { AsyncStream { $0.finish() } }
    func addresses(of node: NodeID, compressedFabricID: UInt64) -> AsyncStream<[PeerAddress]> {
        AsyncStream { $0.finish() }
    }
    func close() {}
}

@Suite(.timeLimit(.minutes(1))) struct ReadmeTests {
    @Test func aLightTurnsOn() async throws {
        let network = InMemoryNetwork()
        let configuration = try DeviceConfiguration(
            vendorID: .test, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "0001",
            uniqueID: "5b1f0c", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
        let device = try await MatterDevice(
            configuration: configuration, endpoints: [.onOffLight(id: 1)],
            attestation: MatterTestCredentials.deviceAttestation(),
            transport: network.transport(), discovery: network.discovery, storage: InMemoryStorage())
        let controller = await MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: await network.transport(),
            discovery: network.discovery)

        let light = try await controller.commission(
            configuration.setupPayload, attestation: MatterTestCredentials.attestationPolicy)
        try await light.invoke(OnOff.On(), endpoint: 1)

        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
    }

    @Test func aClusterOfOnesOwnWorksFromAController() async throws {
        // Given
        let server = ClusterServer(Fan.self, revision: 1, features: [.multiSpeed]) { cluster in
            cluster.add(Fan.speed, 0, write: .operate, isPersistent: true, accepts: { $0 <= 10 })
            cluster.on(Fan.Boost.self) { _, context in
                try await context.set(Fan.speed, to: 10)
                return NoFields()
            }
            cluster.add(Fan.Jammed.self)
        }
        let fan = DeviceEndpoint(
            id: 1, deviceTypes: [.init(id: 0x002b, revision: 2)], clusters: [.identify(type: 0), server])
        #expect(
            fan.missingRequirements.map(\.description) == [
                "Fan requires the cluster Groups (0x4)", "Fan requires the cluster Fan Control (0x202)",
            ])
        var configuration = try DeviceConfiguration(
            vendorID: .test, productID: 0x8000, vendorName: "Example", productName: "Fan", serialNumber: "0001",
            uniqueID: "5b1f0c", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
        configuration.savesEventLog = true
        let socket = try await UDPTransport()
        let device = try await MatterDevice(
            configuration: configuration, endpoints: [fan], attestation: MatterTestCredentials.deviceAttestation(),
            transport: socket, discovery: NoDiscovery(), storage: NoStorage())
        let controller = await MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
            discovery: NoDiscovery())
        let node = try await controller.commission(
            configuration.setupPayload, at: PeerAddress(host: "127.0.0.1", port: socket.localPort),
            attestation: MatterTestCredentials.attestationPolicy)

        // When
        try await node.invoke(Fan.Boost(), endpoint: 1)

        // Then
        #expect(try await node.read(Fan.speed, endpoint: 1) == 10)
        try await node.write(Fan.speed, 3, endpoint: 1)
        #expect(await device.value(of: Fan.speed, endpoint: 1) == 3)
        await #expect(throws: NodeError.refused(.constraintError, clusterCode: nil)) {
            try await node.write(Fan.speed, 11, endpoint: 1)
        }
        try await device.send(Fan.Jammed(speed: 10), endpoint: 1)
        var events = node.events(of: Fan.Jammed.self, endpoint: 1).makeAsyncIterator()
        #expect(try await events.next()?.speed == 10)
        await controller.stop()
        await device.stop()
    }

    @Test func theSnippetsCompile() {
        _ = controlADevice
        _ = addADevice
        _ = controlAHome
        _ = exploreADevice
        _ = showALostLight
        _ = beADevice
    }
}
