// Commissions one of the SDK's example lights and uses it.
//
//     interop-controller <setup code> [<what to do>]
//
// With `groups`, it commands the light as a member of a group instead. With `resume`, it comes back to the light after
// a restart, which the standard input announces with a line. With `bridge`, it looks at what is behind a bridge.
// With `clusters`, it reads the clusters that any node can have and those of a home, and heats it. With `lock`, it opens a
// door, whose lock sleeps. With `home`, it only reads the clusters of a home, and `provider` asks for new software. `Scenario` has the others.
import Foundation
import Matter
import MatterClusters
import MatterNIO
import MatterTestCredentials

actor MemoryStorage: MatterStorage {
    private var bytes: [UInt8]?
    func load() -> [UInt8]? { bytes }
    func save(_ bytes: [UInt8]) { self.bytes = bytes }
}

struct Failure: Error {
    var step: String
}

func check(_ condition: Bool, _ step: String) throws {
    guard condition else { throw Failure(step: step) }
    print("ok", step)
}

/// The bridge has an aggregator at endpoint 1, and lights behind it.
func exploreBridge(_ bridge: MatterNode, _ controller: MatterController) async throws {
    let endpoints = try await bridge.readEndpoints()
    for endpoint in endpoints {
        print("  endpoint", endpoint.id, endpoint.deviceTypes.map(\.id), "in", endpoint.parent.map { "\($0)" } ?? "-")
    }
    let aggregator = endpoints.first { $0.deviceTypes.contains { $0.id == 0x000e } }
    try check(endpoints.contains { $0.parent == aggregator?.id && $0.clusters.contains(OnOff.id) }, "find the lights")
    // Not the rest: the SDK's bridge can't tell all of its power sources, and then says nothing at all.
    let bridged = AttributePath(cluster: BridgedDeviceBasicInformation.id)
    try check(
        try await readNodeClusters(of: bridge, bridged) == [BridgedDeviceBasicInformation.id], "read bridged devices")
    var changes = bridge.endpoints().makeAsyncIterator()
    try check(try await changes.next() == endpoints, "follow the endpoints")
    await controller.stop()
}

func run() async throws {
    let controller = await MatterController(
        authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
        discovery: try await MulticastDiscovery())

    let light = try await controller.commission(
        code: CommandLine.arguments[1], attestation: MatterTestCredentials.attestationPolicy)
    print("ok commission, with attestation")
    if CommandLine.arguments.last == "bridge" { return try await exploreBridge(light, controller) }
    if CommandLine.arguments.last == "clusters" {
        let missing = clustersOfAnyNode.subtracting(try await readNodeClusters(of: light))
        try check(missing.isEmpty, "read the clusters of any node")
        try await useNodeCommands(light)
        let lacking = clustersOfAHome.subtracting(try await readHomeClusters(of: light))
        _ = try await readEnergyClusters(of: light)
        print("ok name all that it has: \(try await nameEverything(of: light)) attributes")
        try check(lacking.isEmpty, "read the clusters of a home")
        try await driveThermostat(light)
        return await controller.stop()
    }
    if CommandLine.arguments.last == "lock" {
        try check(try await readNodeClusters(of: light).contains(IcdManagement.id), "read how a node sleeps")
        try check(try await readHomeClusters(of: light).contains(DoorLock.id), "read a lock")
        try await driveLock(light)
        return await controller.stop()
    }
    if CommandLine.arguments.last == "home" {
        try check(try await !readHomeClusters(of: light).isEmpty, "read the clusters of a home")
        return await controller.stop()
    }
    if let scenario = Scenario.named(CommandLine.arguments.last ?? "") {
        try await scenario.run(on: light)
        return await controller.stop()
    }
    if CommandLine.arguments.last == "provider" {
        try await askForSoftware(light)
        return await controller.stop()
    }
    if CommandLine.arguments.last == "groups" { return try await useGroups(light, controller) }
    if CommandLine.arguments.last == "resume" { return try await comeBack(to: light, controller) }

    try await light.invoke(OnOff.Off(), endpoint: 1)
    try check(try await light.read(OnOff.onOff, endpoint: 1) == false, "command and read")
    try check(try await light.read(Descriptor.serverClusters, endpoint: 1).contains(OnOff.id), "read a list")

    let everything = try await light.read([AttributePath()])
    print("ok read everything:", everything.count, "attributes")
    try check(everything.count > 100, "wildcard read")

    // More than a node takes at once, and with a subscription, more than it follows at once.
    let paths = everything.prefix(40).map(\.path)
    try check(Set(try await light.read(paths).map(\.path)) == Set(paths), "read 40 attributes")
    var updates = light.updates(of: paths).makeAsyncIterator()
    guard case .reports(let followed)? = await updates.next() else { throw Failure(step: "follow 40 attributes") }
    try check(Set(followed.map(\.path)) == Set(paths), "follow 40 attributes")
    let lamp = try await light.readEndpoints().first { $0.id == 1 }
    try check(lamp?.features(of: LevelControl.self)?.contains(.lighting) == true, "read the endpoints")

    try await light.write(BasicInformation.nodeLabel, "Swift", endpoint: 0)
    try check(try await light.read(BasicInformation.nodeLabel, endpoint: 0) == "Swift", "write")

    var values = light.values(of: OnOff.onOff, endpoint: 1).makeAsyncIterator()
    try check(try await values.next() == false, "subscribe")
    try await light.invoke(OnOff.On(), endpoint: 1)
    try check(try await values.next() == true, "report of a change")

    try await light.invoke(LevelControl.MoveToLevel(level: 254), endpoint: 1)
    try await light.invoke(LevelControl.MoveToLevel(level: 1, transitionTime: .seconds(10)), endpoint: 1)
    try await Task.sleep(for: .seconds(1))
    try await light.invoke(LevelControl.Stop(), endpoint: 1)
    let level = try await light.read(LevelControl.currentLevel, endpoint: 1) ?? 0
    try check((100..<254).contains(level), "dim, and stop on the way")
    try await light.invoke(LevelControl.StepWithOnOff(.down, size: 254), endpoint: 1)
    try check(try await values.next() == false, "dim until it turns off")
    try await light.invoke(OnOff.OnWithTimedOff(onTime: .seconds(1)), endpoint: 1)
    try check(try await values.next() == true, "turn on for a second")
    try check(try await values.next() == false, "which ends")
    try await light.invoke(OnOff.On(), endpoint: 1)

    try await light.invoke(ColorControl.MoveToHueAndSaturation(hue: 85, saturation: 254), endpoint: 1)
    try await Task.sleep(for: .milliseconds(200))
    try check(try await light.read(ColorControl.currentHue, endpoint: 1) == 85, "change the color")
    try check(try await light.read(ColorControl.colorMode, endpoint: 1) == .hueAndSaturation, "by its hue")
    try await light.invoke(ColorControl.MoveToColor(x: 20000, y: 21000), endpoint: 1)
    try await Task.sleep(for: .milliseconds(200))
    try check(try await light.read(ColorControl.currentX, endpoint: 1) == 20000, "by a point")
    try await light.invoke(ColorControl.StepColor(x: -1000, y: 0), endpoint: 1)
    try await Task.sleep(for: .milliseconds(200))
    try check(try await light.read(ColorControl.currentX, endpoint: 1) == 19000, "and back a step")
    try await light.invoke(ColorControl.MoveToColorTemperature(mireds: 300), endpoint: 1)
    try await light.invoke(ColorControl.MoveColorTemperature(.up, rate: 20), endpoint: 1)
    try await Task.sleep(for: .seconds(1))
    try await light.invoke(ColorControl.StopMoveStep(), endpoint: 1)
    let mireds = try await light.read(ColorControl.colorTemperatureMireds, endpoint: 1)
    try check((305..<350).contains(mireds), "by its warmth, and stop on the way")

    var starts = light.events(of: BasicInformation.StartUp.self, endpoint: 0).makeAsyncIterator()
    try check(
        try await starts.next()?.softwareVersion == light.read(BasicInformation.softwareVersion, endpoint: 0), "event")

    do {
        _ = try await light.read(OnOff.onOff, endpoint: 99)
        throw Failure(step: "refusal")
    } catch NodeError.refused(.unsupportedEndpoint, _) { print("ok refusal") }

    // The list of who may do what, with an entry added.
    let list = AccessControl.acl
    let entries = try await light.read(list, endpoint: 0)
    let viewer = AccessControl.Entry(privilege: .view, authMode: .certificate, subjects: [7])
    // The light tells of each entry that changes.
    let accessChanges = EventPath.event(AccessControl.AccessControlEntryChanged.self, endpoint: 0)
    let known = try await light.readEvents([accessChanges]).count
    try check(known > 0, "read events")
    var changes = light.updates(of: [], events: [accessChanges]).makeAsyncIterator()
    guard case .events(let first)? = await changes.next(), first.count == known else {
        throw Failure(step: "subscribe to events")
    }
    print("ok subscribe to events")
    try await light.write(list, entries + [viewer], endpoint: 0)
    guard case .events(let news)? = await changes.next(),
        try news[0].result.get().value(as: AccessControl.AccessControlEntryChanged.self).changeType == .removed
    else {
        throw Failure(step: "report of an event")
    }
    print("ok report of an event")
    try check(try await light.read(list, endpoint: 0).count == entries.count + 1, "write a list")

    // A second controller joins with the one-time code, over a timed command.
    let other = await MatterController(
        authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
        discovery: try await MulticastDiscovery())
    let shared = try await other.commission(
        try await light.openCommissioningWindow(), attestation: MatterTestCredentials.attestationPolicy)
    try check(try await shared.read(OnOff.onOff, endpoint: 1) == true, "share with a second controller")

    try await light.remove()
    try check(try await shared.read(OnOff.onOff, endpoint: 1) == true, "remove the first fabric")
    await controller.stop()
    await other.stop()
}

/// The light keeps what it takes to resume across restarts.
func comeBack(to light: MatterNode, _ controller: MatterController) async throws {
    try await light.invoke(OnOff.On(), endpoint: 1)
    print("ready for the restart")
    _ = readLine()
    for _ in 1...3 {
        // The first attempt can still use the session that the light lost.
        guard let isOn = try? await light.read(OnOff.onOff, endpoint: 1) else { continue }
        print("ok come back, light on:", isOn)
        await controller.stop()
        return
    }
    throw Failure(step: "come back")
}

/// One message commands a group, and nothing answers it.
func useGroups(_ light: MatterNode, _ controller: MatterController) async throws {
    let accessControlList = AccessControl.acl
    let entries = try await light.read(accessControlList, endpoint: 0)
    var values = light.values(of: OnOff.onOff, endpoint: 1).makeAsyncIterator()
    let isOn = try await values.next()

    let groups = try await MatterGroups(controller: controller, storage: MemoryStorage())
    let group = try await groups.create(name: "Kitchen")
    try await groups.add(light, endpoint: 1, to: group)
    try check(
        try await light.invoke(Groups.ViewGroup(group: group.id), endpoint: 1).name == "Kitchen", "join a group")
    try await groups.invoke(OnOff.Toggle(), on: group)
    try check(try await values.next() != isOn, "command a group")
    try await groups.invoke(OnOff.Toggle(), on: group)
    try check(try await values.next() == isOn, "command it again")

    try await groups.remove(light, endpoint: 1, from: group)
    let groupKeyMap = GroupKeyManagement.groupKeyMap
    try check(try await light.read(groupKeyMap, endpoint: 0).isEmpty, "leave a group")
    try check(try await light.read(accessControlList, endpoint: 0).count == entries.count, "without a trace")
    await controller.stop()
}

try await run()
print("PASS")
exit(0)
