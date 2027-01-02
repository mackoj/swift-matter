# Changelog

## 0.7.0 (2027-01-02)

Every cluster, typed. Nothing breaks: what 0.6 had keeps its names and its types.

- `MatterClusters` is a new product, for the clusters that the protocol itself doesn't use: an app that doesn't import it
  [doesn't pay for them](docs/where-clusters-live.md). It has what any node can have, besides its function: the power
  source, the language and units, the clock, the diagnostics, the labels, the software updates, the bindings, the actions
  of a bridge, and how a node sleeps. `Groupcast` is provisional in the Matter SDK.
- It also has the 50 clusters of sensors, closures, climate and appliances, such as `DoorLock`, `Thermostat`, `FanControl`,
  `WindowCovering` and `SmokeCoAlarm`. Those that are alike share a protocol, so one function shows any of them:
  `ModeCluster`, `OperationalStateCluster`, `AlarmCluster`, `ResourceMonitoringCluster` and
  `ConcentrationMeasurementCluster`. `SoilMeasurement`, `AmbientContextSensing` and `TemperatureAlarm` are provisional in
  the Matter SDK.
- It also has the 15 clusters of energy, such as `ElectricalPowerMeasurement`, `EnergyEvse`, `WaterHeaterManagement` and
  `CommodityTariff`. Those of water heaters, preferences, prices, tariffs, meters, the grid and
  `DeviceEnergyManagementMode` are provisional in the Matter SDK.
- It also has the 31 clusters of televisions, cameras, network gear, shared fabrics and TLS certificates, such as
  `MediaPlayback`, `ContentLauncher`, `CameraAvStreamManagement`, `WiFiNetworkManagement` and `JointFabricDatastore`. They
  are types to read, write and command with: the library has no TCP and no WebRTC, so it can't get the pictures of a
  camera. `ContentControl` and `JointFabricAdministrator` are provisional in the Matter SDK.
- Their numbers have a unit: `Pressure`, `Flow`, `Illuminance`, `ElapsedSeconds`, `Money`, and for electricity `Voltage`,
  `ElectricCurrent`, `Power`, `Energy`, `Frequency` and those of reactive and apparent power.
- It also has the names of the clusters, attributes, commands, events, device types and semantic tags of Matter 1.6.1,
  and the revisions of the clusters and device types: `OnOff.id.name`, `attribute.name(in: cluster)`, `tag.name`. An
  app can show a device that it has no types for.
- `NodeEndpoint.all(reportedIn:)` makes the endpoints of a node out of the reports that an app already has, without the
  second subscription of `endpoints()`.
- `AccessControl`, `GeneralCommissioning`, `AdministratorCommissioning`, `OperationalCredentials` and `GroupKeyManagement`
  are new in `Matter`: who may do what on a node, and the fabrics it belongs to.
- `EpochSeconds` and `EpochMicroseconds` are the dates of the protocol, and give a `MatterDate`.
- `OnOff`, `LevelControl` and `ColorControl` are generated from the Matter SDK's own description, and complete: the
  finer hue, the color loop, the primaries, the frequency and the times of turning on and off are new. What they had
  keeps its name.
- A device follows Matter 1.4.2. Its lights and plugs remember scenes, as that version requires, and come back to them with
  their fades: `ScenesManagement` is in `Matter`, and `ClusterServer.scenes()` is for your own endpoints.
- Administrators can check the vendor of each fabric of a device, and read the certificates of all its fabrics for that.
- An endpoint shows the effects of `Identify.TriggerEffect` through `identifyTime`, as it does when it identifies itself.
- `DeviceEndpoint.missingRequirements`, in `MatterTesting`, tells what an endpoint of yours lacks: the clusters and commands
  that its type of device requires, and the attributes that its clusters do. The SDK's conformance tests pass on every
  endpoint that the library offers.
- `ClusterEnumeration` and `ClusterBitmap` are for a cluster's own types. They keep a value that a newer device sends.

## 0.6.0 (2027-01-01)

An API that is hard to misuse. Breaking changes, collected once: [the migration guide](docs/migrating-to-0.6.md) goes through them in order.

- `MatterTesting` is a new product: a network, a discovery and a storage in memory, to test an app without a device.
- The async functions of `MatterNode` and `CommandContext` run where they are called from, such as the
  main actor. They used to leave it for no reason.
- **Breaking:** a cluster is a type that conforms to `Cluster`, and its attributes, commands and events belong to it. A
  cluster of your own declares `Attribute<UInt8>(0x0000)` instead of `Attribute<UInt8>(id, 0x0000)`, and
  `typealias Cluster = Fan` instead of `static let cluster = Fan.id`.
- **Breaking:** `ClusterServer(Fan.self, revision: 1, features: [.multiSpeed]) { cluster in … }` replaces
  `ClusterServer(id:revision:features:)`. Adding what belongs to another cluster doesn't compile: it used to stop the
  program.
- Two endpoints with one number, two clusters of a kind or whites that don't exist make `MatterDevice.init` throw a
  `DeviceDescriptionError`. They used to stop the program.
- Features have names, and a controller reads them: `light.read(LevelControl.featureMap, endpoint: 1)`.
- **Breaking:** numbers have their unit. `.celsius(21.5)` and `.percent(45)` for the sensors, `.seconds(1.5)` for a fade,
  `Duration` for `updates(minInterval:maxInterval:)`, `SessionParameters` and the time of an event, `MatterDate` for a
  certificate. The protocol's own number stays at hand in `rawValue`.
- **Breaking:** `Passcode` and `Discriminator` are valid once they exist, and can be drawn with `random()`.
  `SetupPayload.init` and `DeviceConfiguration.setupPayload`, now a property, don't throw anymore.
  `SetupPayload.discriminator` is `nil` for a code made of digits, and `matches(_:)` finds its device.
- **Breaking:** `DeviceConfiguration.init` throws for a name or a serial number that is too long, and takes the versions.
- **Breaking:** each operation has its own errors. `commission` throws a `CommissioningError`, which tells a wrong code from
  an absent device or one that is in too many fabrics. What a `MatterNode` does throws a `NodeError`, where `.noAnswer` may
  have been carried out and `.unreachable` was not. A setup code throws a `SetupCodeError`, and groups a `GroupError`.
  `MatterError` keeps certificates, stored states and what a device's own command refuses.
- **Breaking:** the public enums that can gain a case are `@nonexhaustive`: a `switch` needs `@unknown default`.
- A wrong passcode is told within seconds, instead of "not found" after 45. Cancelling a read or an addition ends it at
  once, and so does `stop()`.
- **Breaking:** creating a `MatterController` or a `MatterDevice` starts it, so that `start()` is gone and can't be
  forgotten. They stop with `stop()` or when nothing holds them anymore, nor their streams.
- **Breaking:** a controller and a device own their `MatterTransport` and their `MatterDiscovery`, which have a `close()`
  for the end: give each its own. Their sockets used to stay open. `MulticastDiscovery.shutdown()` is now `close()`.
- A stopped controller throws `NodeError.notRunning`, and a stopped device `MatterError.notRunning`.
- `MatterNode.read(_:)` and `updates(of:)` take any number of paths, whatever the node accepts at a time.
- **Breaking:** they give `NodeReports`, a collection with `value(of:endpoint:)`, instead of an array. A path is written
  `.attribute(OnOff.onOff, endpoint: 1)` or `.event(BasicInformation.StartUp.self, endpoint: 0)`.
- `MatterNode.readEndpoints()` and `endpoints()` tell what a node is made of: device types, clusters, features, tags and
  the parts of a bridge.
- `MatterNode.presence()` tells when a node is lost and when it is back, and `reconnect()` tries at once. **Breaking:**
  `NodeUpdate.unreachable` says when the next attempt is.
- Swift 6.2.3 or later.
- The README now asks for `.upToNextMinor(from:)`: until 1.0, a minor version can break your code, and `from:` accepts it.

Fixed: a command or a write too large for a message stopped the program. It throws `NodeError.tooLarge`.

## 0.5.0 (2027-01-01)

Lights with a color.

- A controller has the commands and attributes of `ColorControl`: hue and saturation, x and y, and color temperature.
- `DeviceEndpoint.colorTemperatureLight` and `colorLight` make lights that fade from a color to another, stop on the way,
  and start with the white their owner chose. `MatterDevice.colors(endpoint:)` gives each color on the way, and
  `setColor(_:endpoint:)` changes it.
- The white follows the brightness, like that of a light bulb, if a client asks for it in `LevelControl.options`.

Fixed, in a device: a slow change of brightness ended up to one level's time late.

## 0.4.1 (2027-01-01)

- Controllers and devices resume sessions: two nodes that know each other reconnect without exchanging certificates and
  signatures again. Either side falls back to a full handshake when it has nothing to resume, such as after a restart.

## 0.4.0 (2027-01-01)

Lights that fade, turn off by themselves, and start as their owner chose: the lighting features of On/Off and Level
Control.

- A device applies transition times. `values(of: LevelControl.currentLevel, endpoint:)` gives each level on the way, up to
  50 a second, where it used to give the last one alone.
- New commands: `LevelControl.Move`, `Step` and `Stop`, with their `WithOnOff` twins, `OnOff.OnWithTimedOff`,
  `OffWithEffect` and `OnWithRecallGlobalScene`.
- New attributes: `LevelControl.remainingTime` and `startUpCurrentLevel`, `OnOff.onTime`, `offWaitTime`, `startUpOnOff`
  and `globalSceneControl`.
- `ClusterServer.onOff(isOn:)` and `levelControl(level:)` have all of it, and so do lights and plugs.

Fixed, in a device: a level command obeys its own options, `OnLevel` is applied, and a `Move` at rate 0 or a `Step` of
size 0 is refused.

## 0.3.0 (2027-01-01)

Groups: one message commands several devices.

- `MatterGroups` makes groups, puts devices in them and commands them. It needs a `MatterStorage` of its own.
- Lights and plugs have the Groups cluster, and carry out the commands and writes sent to their groups. Your own endpoints
  do too with `ClusterServer.groups()`.
- A device keeps up to three key sets for each fabric, and four groups for each endpoint that can be in groups.
- Access control entries for groups give access.
- `MatterTransport.listen(to:)` is new. Without it, a transport of yours still works, but hears no message to a group.

Fixed, in a device: when a commissioning is undone, the key sets that other fabrics wrote meanwhile stay.

## 0.2.1 (2027-01-01)

Fixed, in a device:

- An attribute that changes more often than every 10 ms is reported. Each change used to put the report off.
- A change just as a report starts no longer ends the subscription.
- The root certificate of a fabric being added is listed once.

## 0.2.0 (2027-01-01)

Events, for devices and controllers.

- A device declares its events with `ClusterServer.add(_:read:)` and tells of them with `MatterDevice.send(_:endpoint:)`.
  It remembers the last 64, in memory unless `DeviceConfiguration.savesEventLog` is set.
- Every device tells when it starts, stops, leaves a fabric, and when its access control list changes.
- A controller reads events with `MatterNode.readEvents(_:from:)` and follows them with `MatterNode.events(of:endpoint:)`
  or `updates(of:events:from:minInterval:maxInterval:)`.

Fixed, in a device: an answer about an item added to a list says so. Without it, the SDK's clients could take a refusal
for a success.

Breaking: `NodeUpdate` has a new case, `events`, and `MatterNode.updates` has new parameters, with defaults.

## 0.1.1 (2027-01-01)

The SDK's certification scripts now run against the device (`Interop/run.sh certification`), and its vectors for
certificates, attestation and setup codes are part of `swift test`. They found what follows.

Security:

- A controller refuses malformed attestation certificates and certification declarations: wrong versions, extensions or
  algorithms, missing fields, ambiguous product names, an issuer that was not valid at the time, and official
  declarations signed with the SDK's public test key.
- Operational certificates with invalid, repeated or missing identifiers, or that end before they begin, are refused.
- A fabric removed while a fail-safe is armed no longer comes back when it expires.
- The fail-safe can't be extended beyond 15 minutes in all.

Fixed, in a controller:

- Products sold under another brand than their certificates' are accepted, when their declaration says so.
- Vendor and product numbers in a certificate's own attributes prevail over those in its common name.

Fixed, in a device:

- A passcode session arms the fail-safe for a minute.
- Commands that act on a fabric are refused with `UNSUPPORTED_ACCESS` before there is one.
- Disarming the fail-safe, or closing the window, over a passcode session is answered before the session ends. Leaving a
  fabric ends its session at once.
- A signing request made to add a fabric can't be used to update one, nor the reverse.
- A late timed request is answered with `TIMEOUT`, and an unknown regulatory location with `ValueOutsideRange`.
- Requests for a cluster's own attribute in every cluster, and subscriptions that lead nowhere, are refused with
  `INVALID_ACTION`.
- The access control list takes entries for groups, which give nothing yet, and refuses targets that can't exist.
- Writing `IdentifyTime` starts the countdown. Subscribers hear of its start and end, not of each second.
- `InterfaceEnabled` can be written, but not to `false`.
- `AdminFabricIndex` is null once the fabric that opened the window has left.
- A new fabric gets a new index, rather than that of the last one to leave.
- A session resumption request with one of its two fields is refused.

## 0.1.0 (2026-12-31)

The first version: a controller and a device, over UDP, with mDNS. Checked in both directions against connectedhomeip at
commit 267e7397b187.
