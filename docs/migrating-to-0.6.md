# Moving from 0.5 to 0.6

Version 0.6 collects the breaking changes that make the library harder to misuse. Take them in this order: each step leaves
fewer errors from the compiler. You need Swift 6.2.3 or later.

Ask for `.upToNextMinor(from: "0.6.0")` in `Package.swift`. The README of 0.5 said `from: "0.5.0"`, which takes any
version below 1.0, this one included: to stay on 0.5 for now, write `.upToNextMinor(from: "0.5.0")`.

What is stored doesn't change: a `FabricAuthority`, a device's storage and your `NodeID`s are read as before.

## 1. Creating starts

`start()` is gone. Creating a controller or a device starts it, so add `await`:

```swift
// 0.5
let controller = MatterController(authority: authority, transport: transport, discovery: discovery)
await controller.start()

// 0.6
let controller = await MatterController(authority: authority, transport: transport, discovery: discovery)
```

- Remove `try await device.start()` too. `try await MatterDevice(…)` throws what `start()` used to throw.
- Keep the controller and the device somewhere. They stop when nothing holds them: neither you, nor a `MatterNode`, nor a
  stream that you iterate.
- Give each one its own transport and discovery. `stop()` closes them, and a controller that has stopped doesn't start
  again: create another.

If you wrote a `MatterTransport` or a `MatterDiscovery`, add `func close() async`. Close the sockets in it, end the streams,
which may be called more than once. `MulticastDiscovery.shutdown()` is now `close()`, and `UDPTransport.close()` doesn't throw.

## 2. Numbers have their unit

| 0.5 | 0.6 |
|---|---|
| `MoveToLevel(level: 1, transitionTime: 15)` | `MoveToLevel(level: 1, transitionTime: .seconds(1.5))` |
| `OnOff.OnWithTimedOff(onTime: 100)` | `OnOff.OnWithTimedOff(onTime: .seconds(10))` |
| `Identify.Identify(time: 5)` | `Identify.Identify(time: .seconds(5))` |
| `.temperatureSensor(id: 2, value: 2150)` | `.temperatureSensor(id: 2, value: .celsius(21.5))` |
| `.humiditySensor(id: 3, value: 4500)` | `.humiditySensor(id: 3, value: .percent(45))` |
| `Double(temperature) / 100` | `temperature.celsius`, and `humidity.percent` |
| `updates(of: paths, minInterval: 0, maxInterval: 60)` | `updates(of: paths, minInterval: .zero, maxInterval: .seconds(60))` |
| `SessionParameters(idleInterval: 500, …)` | `SessionParameters(idleInterval: .milliseconds(500), …)` |
| `EventTime.since1970(milliseconds)` | `EventTime.date(date)`, and `date.since1970` is a `Duration` |
| `EventTime.sinceStart(milliseconds)` | `EventTime.sinceStart(duration)` |

The protocol's own number is still there, in `rawValue`: `Temperature(rawValue: 2150)`.
The dates of a `MatterCertificate` are a `MatterDate?`: `notAfter` is `nil` when the certificate doesn't expire.

## 3. Setup codes are valid once they exist

```swift
// 0.5
let configuration = DeviceConfiguration(…, passcode: 20_202_021, discriminator: 3840)
print(try configuration.setupPayload().manualCode)

// 0.6
let configuration = try DeviceConfiguration(…, passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
print(configuration.setupPayload.manualCode)
```

- `DeviceConfiguration.init` throws for a name, a serial number or an identifier that is too long. It also takes the
  versions, such as `softwareVersion:`, which can't be changed afterwards.
- A real product draws its codes once, with `Passcode.random()` and `Discriminator.random()`.
- `SetupPayload.discriminator` is `nil` for a code made of digits, which has four bits of it only. To find the device of a
  code, use `payload.matches(node)` instead of comparing discriminators.
- `SetupPayload.flow` is an enum: `.standard` instead of `0`.

## 4. Clusters are types

This is for clusters of your own, and for attributes that you named by number.

```swift
// 0.5
enum Fan {
    static let id: ClusterID = 0xfff1_fc00
    static let speed = Attribute<UInt8>(id, 0x0000)
    struct Boost: FieldlessCommand {
        static let cluster = Fan.id
        static let id: CommandID = 0x00
    }
}
var server = ClusterServer(id: Fan.id, revision: 1, features: 1)
server.add(Fan.speed, 0)

// 0.6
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
}
let server = ClusterServer(Fan.self, revision: 1, features: [.multiSpeed]) { cluster in
    cluster.add(Fan.speed, 0)
}
```

- An event has `typealias Cluster = Fan` too.
- In a function that takes any command or event, `Command.cluster` is now `Command.Cluster.id`.
- A cluster without features needs no `Features`, and its server no `features:`.
- A function of yours that takes any attribute has one more generic parameter:
  `func value<C: Cluster, Value>(of attribute: Attribute<C, Value>)`.
- `MatterDevice.init` throws a `DeviceDescriptionError` for mistakes that used to stop the program.

## 5. Paths and reports

| 0.5 | 0.6 |
|---|---|
| `AttributePath(OnOff.onOff, endpoint: 1)` | `AttributePath.attribute(OnOff.onOff, endpoint: 1)`, or `.attribute(…)` in a list |
| `EventPath(BasicInformation.StartUp.self, endpoint: 0)` | `EventPath.event(BasicInformation.StartUp.self, endpoint: 0)` |
| `reports.first { $0.path == path }` | `try reports.value(of: OnOff.onOff, endpoint: 1)` |
| `case .unreachable:` | the same, or `case .unreachable(let nextAttempt):` |

Remove the code that splits requests: `read(_:)` and `updates(of:)` take any number of paths. `readEndpoints()` replaces
reading `Descriptor` by hand, and `presence()` tells when a light is lost.

## 6. Each operation has its errors

`MatterError` was for everything. An app now catches the error of what it does:

| You call | You catch |
|---|---|
| `controller.commission(…)` | `CommissioningError` |
| anything on a `MatterNode` | `NodeError` |
| `controller.commissionableNodes()` | `NodeError.notRunning`, and what your `MatterDiscovery` throws |
| `SetupPayload(code:)`, `Passcode(_:)`, `Discriminator(_:)` | `SetupCodeError` |
| `MatterGroups` | `GroupError`, and `NodeError` for what a node refuses |
| `MatterDevice`, certificates, stored states | `MatterError`, and `DeviceDescriptionError` when it is created |

| 0.5 | 0.6 |
|---|---|
| `MatterError.invalidSetupCode` | `CommissioningError.invalidCode(reason)` |
| `MatterError.wrongPasscode` | `CommissioningError.wrongPasscode` |
| `MatterError.notFound` while adding | `CommissioningError.noDeviceFound` |
| `MatterError.attestationFailed(reason)` | `CommissioningError.notGenuine(reason)` |
| `MatterError.commissioningFailed(step, code, message)` | `CommissioningError.refused(step, code:message:)`, and `.alreadyAdded`, `.tooManyFabrics`, `.busy` |
| `MatterError.status(status, code)` from a node | `NodeError.refused(status, clusterCode:)` |
| `MatterError.timeout`, `.notFound` from a node | `NodeError.unreachable`: it did nothing. `.noAnswer`: it may have done it |
| `MatterError.sessionRefused(code)` | `NodeError.notInFabric`, `.busy` or `.invalidResponse` |
| `MatterError.closed` | `.notRunning` or `.cancelled` |
| `MatterError.protocolViolation(reason)` | `.invalidResponse(reason)`, and `.tooLarge` for a command that doesn't fit a message |

In a command of a device, `throw MatterError.status(…)` still refuses it.

Public enums can gain cases in a minor release: add `@unknown default` to a `switch` over an error, a `LightColor`, a
`NodeUpdate` or an `EventTime`. The compiler asks for it.

## 7. In your tests

`MatterTesting` has an `InMemoryNetwork`, its `discovery` and an `InMemoryStorage`: remove the ones you wrote. Hold the
device for the whole test, as it leaves the network when nothing holds it.
