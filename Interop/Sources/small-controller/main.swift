// A controller without `MatterClusters`, whose size `Benchmarks/size.sh` checks.
//
//     small-controller <setup code>
import Matter
import MatterNIO
import MatterTestCredentials

let controller = await MatterController(
    authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
    discovery: try await MulticastDiscovery())
let light = try await controller.commission(
    code: CommandLine.arguments[1], attestation: MatterTestCredentials.attestationPolicy)
try await light.invoke(OnOff.Toggle(), endpoint: 1)
for try await isOn in light.values(of: OnOff.onOff, endpoint: 1) { print("the light is", isOn ? "on" : "off") }
