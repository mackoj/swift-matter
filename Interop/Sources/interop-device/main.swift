// A dimmable light and a temperature sensor, for `chip-tool` to use.
//
//     interop-device <state file>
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

let configuration = DeviceConfiguration(
    vendorID: 0xfff1, productID: 0x8000, vendorName: "Example", productName: "Swift Lamp", serialNumber: "SW-1",
    uniqueID: "swift-lamp-1", passcode: 20_202_021, discriminator: 3840)
let device = try await MatterDevice(
    configuration: configuration, endpoints: [.dimmableLight(id: 1), .temperatureSensor(id: 2, value: 2000)],
    attestation: MatterTestCredentials.deviceAttestation(), transport: UDPTransport(port: UDPTransport.matterPort),
    discovery: MulticastDiscovery(), storage: FileStorage(url: URL(fileURLWithPath: CommandLine.arguments[1])))
try await device.start()
print("ready", try configuration.setupPayload().qrCode ?? "")

// The temperature rises each time the light changes, which gives subscribers something to see.
var temperature: Int16 = 2000
for await isOn in await device.values(of: OnOff.onOff, endpoint: 1) {
    print("light", isOn)
    temperature += 1
    try await device.set(TemperatureMeasurement.measuredValue, to: temperature, endpoint: 2)
}
