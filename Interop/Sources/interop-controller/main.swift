// Commissions one of the SDK's example lights and uses it.
//
//     interop-controller <setup code>
import Foundation
import Matter
import MatterNIO
import MatterTestCredentials

struct Failure: Error {
    var step: String
}

func check(_ condition: Bool, _ step: String) throws {
    guard condition else { throw Failure(step: step) }
    print("ok", step)
}

func run() async throws {
    let controller = MatterController(
        authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
        discovery: try await MulticastDiscovery())
    await controller.start()

    let light = try await controller.commission(
        code: CommandLine.arguments[1], attestation: MatterTestCredentials.attestationPolicy)
    print("ok commission, with attestation")

    try await light.invoke(OnOff.Off(), endpoint: 1)
    try check(try await light.read(OnOff.onOff, endpoint: 1) == false, "command and read")
    try check(try await light.read(Descriptor.serverClusters, endpoint: 1).contains(OnOff.id), "read a list")

    let everything = try await light.read([AttributePath()])
    print("ok read everything:", everything.count, "attributes")
    try check(everything.count > 100, "wildcard read")

    try await light.write(BasicInformation.nodeLabel, "Swift", endpoint: 0)
    try check(try await light.read(BasicInformation.nodeLabel, endpoint: 0) == "Swift", "write")

    var values = light.values(of: OnOff.onOff, endpoint: 1).makeAsyncIterator()
    try check(try await values.next() == false, "subscribe")
    try await light.invoke(OnOff.On(), endpoint: 1)
    try check(try await values.next() == true, "report of a change")

    do {
        _ = try await light.read(OnOff.onOff, endpoint: 99)
        throw Failure(step: "refusal")
    } catch MatterError.status(.unsupportedEndpoint, _) { print("ok refusal") }

    // The list of who may do what, with an entry added.
    let list = Attribute<[TLVValue]>(0x001f, 0x0000)
    let entries = try await light.read(list, endpoint: 0)
    let viewer = TLVValue.structure([
        TLVElement(tag: .context(1), value: .uint(1)), TLVElement(tag: .context(2), value: .uint(2)),
        TLVElement(tag: .context(3), value: .array([.uint(7)])), TLVElement(tag: .context(4), value: .null),
    ])
    try await light.write(list, entries + [viewer], endpoint: 0)
    try check(try await light.read(list, endpoint: 0).count == entries.count + 1, "write a list")

    // A second controller joins with the one-time code, over a timed command.
    let other = MatterController(
        authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
        discovery: try await MulticastDiscovery())
    await other.start()
    let shared = try await other.commission(
        try await light.openCommissioningWindow(), attestation: MatterTestCredentials.attestationPolicy)
    try check(try await shared.read(OnOff.onOff, endpoint: 1) == true, "share with a second controller")

    try await light.remove()
    try check(try await shared.read(OnOff.onOff, endpoint: 1) == true, "remove the first fabric")
    await controller.stop()
    await other.stop()
}

try await run()
print("PASS")
exit(0)
