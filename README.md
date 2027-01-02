# swift-matter

[Matter](https://csa-iot.org/all-solutions/matter/), the smart-home protocol, in Swift, for both ends of the
conversation:

- **a controller**: find Matter devices, add them to your own fabric, read them, command them and follow their changes;
- **a device**: make a program or an object that Matter controllers can use.

Pure Swift on [swift-crypto](https://github.com/apple/swift-crypto) and
[SwiftNIO](https://github.com/apple/swift-nio), without Foundation, for Linux as well as Apple platforms. Pure means that
every line here is Swift, and that other packages come from Apple or swiftlang only, some of which contain C. It does not
wrap the C++ SDK, but it is tested against it, in both directions: see [Tests](#tests).

> [!WARNING]
> Version 0: the API can change, no independent party has reviewed its security, and it is not certified. A product sold
> as Matter must be certified by the Connectivity Standards Alliance.

## Control a device

```swift
import Matter
import MatterNIO

// Who you are. Create it once, and keep `authority.encoded()` somewhere safe such as the Keychain.
let authority = try FabricAuthority(vendorID: .test)

let controller = await MatterController(
    authority: authority, transport: try await UDPTransport(), discovery: try await MulticastDiscovery())

// The QR code or the digits printed on the device. Keep `light.id` to find it again with `controller.node(_:)`.
let light = try await controller.commission(code: "34970112332", attestation: policy)

try await light.invoke(OnOff.Toggle(), endpoint: 1)
let isOn = try await light.read(OnOff.onOff, endpoint: 1)

for try await isOn in light.values(of: OnOff.onOff, endpoint: 1) {
    print("the light is", isOn ? "on" : "off")
}

// What the device remembers, then what happens next.
for try await start in light.events(of: BasicInformation.StartUp.self, endpoint: 0) {
    print("the light started, with version", start.softwareVersion)
}
```

Create the controller when your app starts, and keep it: it works from then on. `await controller.stop()` ends the
subscriptions and closes the sockets. So does letting go of the controller, its nodes and their streams. To begin again, as
when an app comes back to the foreground, create another one: it finds the nodes again with `controller.node(_:)`. Each
controller and each device needs a transport and a discovery of its own.

A group of devices takes one message, so that its lights change together:

```swift
let groups = try await MatterGroups(controller: controller, storage: storage)
let kitchen = try await groups.create(name: "Kitchen")
try await groups.add(light, endpoint: 1, to: kitchen)
try await groups.add(plug, endpoint: 1, to: kitchen)

try await groups.invoke(OnOff.On(), on: kitchen)
```

Nothing answers such a message, and one that is lost is not sent again. `storage` keeps the groups and their keys: a place
of their own, like the one of a [device](#be-a-device).

The `attestation` policy says how a device must prove that it is genuine. `AttestationPolicy(trustedAuthorities:declarationSigners:)`
takes the certificates the CSA publishes in its [ledger](https://webui.dcl.csa-iot.org); the library ships none.
`.acceptAnyDevice` skips the proof.

A device already used by another controller, such as Apple Home, joins yours too: turn on pairing mode there and use the
code it shows. `light.openCommissioningWindow()` does the same from here.

### Devices you don't know

Ask a node what it is made of:

```swift
for endpoint in try await light.readEndpoints() {
    print("endpoint", endpoint.id, "is", endpoint.deviceTypes.map(\.id), "and is in", endpoint.parent ?? 0)
    if let features = endpoint.features(of: LevelControl.self), features.contains(.lighting) { print("it dims") }
}
```

`light.endpoints()` gives them as an async sequence, which tells when a lamp is added to a bridge or taken away. An app
that already follows the whole node doesn't need it: `NodeEndpoint.all(reportedIn: values)` makes them out of the last
value of each attribute.

`MatterClusters` has the names of the standard numbers, even those it has no type for:

```swift
import MatterClusters

print(endpoint.deviceTypes.compactMap(\.id.name))  // Dimmable Light
print(endpoint.tags.compactMap(\.name))  // Left, Kitchen
print(OnOff.id.name ?? "?", AttributeID.featureMap.name(in: OnOff.id) ?? "?")  // On/Off, Feature Map
```

Read as many attributes as you like at once, and follow them with `light.updates(of:)`, in one subscription:

```swift
let reports = try await light.read([
    .attribute(OnOff.onOff, endpoint: 1), .attribute(LevelControl.currentLevel, endpoint: 1),
])
let level = try reports.value(of: LevelControl.currentLevel, endpoint: 1)
```

### A lost light

`values(of:)` stays silent while a light is unplugged: its last value is not the truth anymore. A screen can show it:

```swift
for await presence in light.presence() {
    switch presence {
    case .reachable: row.isGreyedOut = false
    case .unreachable: row.isGreyedOut = true
    @unknown default: break
    }
}
```

The controller keeps trying, less and less often. `.unreachable(nextAttempt:)` says when, and `await light.reconnect()`
tries now.

### More than lights

Locks, thermostats, fans, blinds, sensors, appliances, televisions and routers are in `MatterClusters`:

```swift
import MatterClusters

try await lock.invoke(DoorLock.UnlockDoor(pinCode: OctetString(Array("135790".utf8))), endpoint: 1)

try await thermostat.write(Thermostat.systemMode, .heat, endpoint: 1)
try await thermostat.write(Thermostat.occupiedHeatingSetpoint, .celsius(20.5), endpoint: 1)

try await television.invoke(MediaPlayback.Pause(), endpoint: 1)
try await television.invoke(KeypadInput.SendKey(keyCode: .volumeDown), endpoint: 1)
```

Numbers have their unit, so a kilowatt-hour can't pass for a watt:

```swift
let power = try await washer.read(ElectricalPowerMeasurement.activePower, endpoint: 1)
print(power?.watts ?? 0, "W")

try await station.invoke(
    EnergyEvse.EnableCharging(minimumChargeCurrent: .amperes(6), maximumChargeCurrent: .amperes(16)), endpoint: 1)
```

Clusters that are alike share a protocol, so one function does for an oven, a washing machine or a robot:

```swift
func modeName<C: ModeCluster>(_ cluster: C.Type, of node: MatterNode) async throws -> String? {
    let current = try await node.read(C.currentMode, endpoint: 1)
    return try await node.read(C.supportedModes, endpoint: 1).first { $0.mode == current }?.label
}

let program = try await modeName(LaundryWasherMode.self, of: washer)
```

So do `OperationalStateCluster`, `AlarmCluster`, `ResourceMonitoringCluster` for filters and tanks, and
`ConcentrationMeasurementCluster` for what is in the air.

### When it fails

Each operation has its errors, and each error is something you can tell your user:

```swift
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
```

Reading, writing and commanding throw a `NodeError`. Two of them look alike, and are not: `.unreachable` means that
nothing was done, and `.noAnswer` that the node stopped answering once it had been asked, and may have done it.
`.notInFabric` is a node that was reset: add it again.

## Be a device

```swift
import Matter
import MatterNIO
import MatterTestCredentials

let configuration = try DeviceConfiguration(
    vendorID: .test, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "0001",
    uniqueID: "5b1f0c", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))

let device = try await MatterDevice(
    configuration: configuration, endpoints: [.onOffLight(id: 1), .temperatureSensor(id: 2)],
    attestation: MatterTestCredentials.deviceAttestation(),
    transport: UDPTransport(port: UDPTransport.matterPort), discovery: MulticastDiscovery(), storage: storage)
print("Scan or type:", configuration.setupPayload.qrCode ?? "", configuration.setupPayload.manualCode)

// From the world to Matter.
try await device.set(TemperatureMeasurement.measuredValue, to: .celsius(21.5), endpoint: 2)

// From Matter to the world.
for await isOn in await device.values(of: OnOff.onOff, endpoint: 1) {
    lamp.isOn = isOn
}
```

`storage` is yours: two functions, `load` and `save`, that keep some bytes across restarts. They hold private keys.

A dimmable light fades by itself: `values(of: LevelControl.currentLevel, endpoint: 1)` gives the levels on the way, up to 50
a second. Lights also turn off after a while when asked, and start after a power cut as their owner chose.

Lights and plugs can be put in groups. Messages to groups come to port 5540, over IPv6: a device on another port does not
hear them.

A `.colorTemperatureLight` makes whites and a `.colorLight` makes colors too. They come in the form that the controller
chose, fades included, and turning them into what your LEDs need is up to you:

```swift
for await color in await device.colors(endpoint: 1) {
    switch color {
    case .hue(let hue, let saturation): lamp.show(hue: hue, saturation: saturation)
    case .xy(let x, let y): lamp.show(x: x, y: y)
    case .temperature(let mireds): lamp.show(mireds: mireds)
    @unknown default: break
    }
}
```

The other way, `try await device.setColor(.temperature(mireds: 370), endpoint: 1)` tells the controllers.

Lights and plugs remember scenes, 16 each, and come back to them by themselves, fades included. An endpoint of your own does
too with the cluster `.scenes()`. A controller uses them with the commands of `ScenesManagement`.

The device says that it follows Matter 1.4.2.

`MatterTestCredentials` identifies the device as a development one: controllers warn about it or refuse it. A product
needs its own certificates.

### Your own clusters

There are endpoints ready for lights, white or in color, plugs, and temperature, humidity, contact and occupancy sensors. Anything else is
described the same way, whether the cluster is in the specification or yours:

```swift
enum Fan: Cluster {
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
```

Only what belongs to `Fan` can be added: anything else doesn't compile. Two endpoints with one number, or two clusters of a
kind, make `MatterDevice.init` throw a `DeviceDescriptionError`.

A controller uses `Fan.speed`, `Fan.Boost` and `Fan.Jammed` like the built-in ones, and asks for the features with
`light.read(Fan.featureMap, endpoint: 1).contains(.multiSpeed)`. The device tells of an event with
`try await device.send(Fan.Jammed(speed: 10), endpoint: 1)`.

A node that comes back to one it knows resumes their last session, without the certificates and signatures of a full
handshake. What that takes is kept in memory only, so that the first connection after a restart is a full handshake.

A device remembers its last 64 events, the most important ones longest. They are lost when it restarts, unless you set
`configuration.savesEventLog = true`: each event is then a call to `storage.save`, which wears flash memory out.

## Test your app

`MatterTesting` puts both ends in one test, over a network in memory: no device, no socket and no waiting.

```swift
import Matter
import MatterTestCredentials
import MatterTesting
import Testing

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
```

`network.setDelivery { _ in .lost }` cuts everyone off, to see what your app does when a device doesn't answer.

An endpoint that you describe yourself can lack something that its type of device must have. A test says what:

```swift
@Test func theFanIsWhole() {
    #expect(fan.missingRequirements.map(\.description) == [])
    // Fan requires the cluster Groups (0x4)
    // Fan requires the cluster Fan Control (0x202)
}
```

It knows the clusters, commands and attributes that Matter 1.6.1 always requires. For what a feature requires, and what
mustn't be there, run the SDK's `TC_DeviceConformance.py` against your device, as
[`Interop/certification.sh`](Interop/certification.sh) does with each endpoint of this library.

## What is not there

| | |
|---|---|
| Bringing a device onto the network | No Bluetooth, Wi-Fi or Thread setup: a device must be on the network already, or be shared by another controller. |
| TCP, over-the-air updates, bridges | No. |
| Pictures of a camera | No: its clusters are there to set it up, but a snapshot needs TCP, and live video needs WebRTC. |
| Groupcast | No. It replaces the Groups cluster on the newest devices: a controller can't add those to a group, and gets `invalidInState`. |
| Battery devices that sleep for long (ICD) | No. |
| Certificate dates | Checked against each other, not against today: the library reads no clock. |
| Lights | No color loops, no 16-bit hue, no effect when they turn off, and no fade when they are only turned on or off. |
| iOS, tvOS, visionOS | `MulticastDiscovery` and groups need the `com.apple.developer.networking.multicast` entitlement, which Apple grants on request. |

## Packages

| Product | |
|---|---|
| `Matter` | The protocol. No I/O: it takes a `MatterTransport`, a `MatterDiscovery` and a `MatterStorage`. |
| `MatterClusters` | More clusters, typed: locks, heating, blinds, sensors, appliances, energy, televisions, cameras, routers, the battery, the clock… Apart, [for their time and size](docs/where-clusters-live.md). |
| `MatterNIO` | UDP and mDNS, on SwiftNIO. |
| `MatterTestCredentials` | The SDK's public test certificates, for development. |
| `MatterTesting` | A network, a discovery and a storage in memory, to test an app without a device, and a check of what an endpoint lacks. |

Two parts of Matter are standards of their own, in packages of their own:
[swift-spake2plus](https://github.com/mackoj/swift-spake2plus) and [swift-mdns](https://github.com/mackoj/swift-mdns).

## Installation

```swift
.package(url: "https://github.com/mackoj/swift-matter", .upToNextMinor(from: "0.6.0"))
```

Swift 6.2.3 or later; macOS 13, iOS 16, tvOS 16, watchOS 9, visionOS 1, Linux.

## Tests

`swift test` runs both roles against each other, over a network that loses and repeats messages, and checks the
encodings against the vectors of the specification and the SDK.

`Interop/run.sh` runs them against the [SDK](https://github.com/project-chip/connectedhomeip)'s own programs, in Linux
containers: `chip-tool` commissions and uses our device, and our controller commissions and uses `chip-lighting-app`, and
commands `chip-all-clusters-minimal-app` in a group. It opens the door of `chip-lock-app` with a code, and sets the
thermostat of `chip-all-clusters-app`, charges a car with `chip-evse-app`, boosts `matter-water-heater-app`, plays on
`chip-tv-app`, and draws a zone on `chip-camera-app`. It also reads the clusters of `MatterClusters` from the SDK's
programs, and checks that nothing is lost on the way. `Interop/run.sh vectors` records what `chip-tool` sends for the
clusters of media, cameras, networks and certificates, which the tests read and write back. Neither has the alarm of
temperatures. Apple Home, Google Home, Home Assistant and store-bought devices have not been tried yet.

`Interop/run.sh certification` runs the SDK's certification tests, `TC_*.py` and some `Test_TC_*.yaml`, against our device.
It takes half an hour; name some tests to run only those. [`Interop/certification.sh`](Interop/certification.sh) lists them, and says
why the others are left out: most need a feature of the table above. This is not a certification, which only the CSA gives.

## License

[MIT](LICENSE). The test certificates and vectors, and the description that the generated clusters are made from, come from
connectedhomeip, under the [Apache License 2.0](LICENSE-APACHE) and with its [notice](NOTICE).
