// A color light, a temperature sensor, a light and a white light, for `chip-tool` to use.
//
//     interop-device <state file> [every-endpoint]
//
// `every-endpoint` adds the other endpoints that the library offers.
import Dispatch
import Foundation
import Matter
import MatterNIO
import MatterTestCredentials

struct FileStorage: MatterStorage {
    let url: URL
    func load() throws -> [UInt8]? {
        FileManager.default.fileExists(atPath: url.path) ? Array(try Data(contentsOf: url)) : nil
    }
    func save(_ bytes: [UInt8]) throws { try Data(bytes).write(to: url, options: .atomic) }
}

let configuration = try DeviceConfiguration(
    vendorID: 0xfff1, productID: 0x8000, vendorName: "Example", productName: "Swift Lamp", serialNumber: "SW-1",
    uniqueID: "swift-lamp-1", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
var endpoints: [DeviceEndpoint] = [
    .colorLight(id: 1), .temperatureSensor(id: 2, value: .celsius(20)), .onOffLight(id: 3),
    .colorTemperatureLight(id: 4),
]
if CommandLine.arguments.contains("every-endpoint") {
    endpoints += [
        .dimmableLight(id: 5), .plug(id: 6), .humiditySensor(id: 7), .contactSensor(id: 8, isClosed: true),
        .occupancySensor(id: 9),
    ]
}
let device = try await MatterDevice(
    configuration: configuration,
    endpoints: endpoints,
    attestation: MatterTestCredentials.deviceAttestation(), transport: UDPTransport(port: UDPTransport.matterPort),
    discovery: MulticastDiscovery(), storage: FileStorage(url: URL(fileURLWithPath: CommandLine.arguments[1])))
print("ready", configuration.setupPayload.qrCode ?? "")

// Takes its leave of the network when it is told to stop.
signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termination.setEventHandler {
    Task {
        await device.stop()
        exit(0)
    }
}
termination.resume()

// The temperature rises each time the light changes, which gives subscribers something to see.
var temperature = Temperature.celsius(20)
for await isOn in await device.values(of: OnOff.onOff, endpoint: 1) {
    print("light", isOn)
    temperature.rawValue += 1
    try await device.set(TemperatureMeasurement.measuredValue, to: temperature, endpoint: 2)
}
