/// What a client may do, each level including the ones below (section 9.10.5.2).
public enum AccessPrivilege: UInt8, Hashable, Sendable, Comparable {
    case view = 1
    case proxyView = 2
    case operate = 3
    case manage = 4
    case administer = 5

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

extension AccessPrivilege: TLVConvertible {
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) {
        guard let privilege = AccessPrivilege(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
        self = privilege
    }
}

/// Who sent a command, and the means to act on the device.
public struct CommandContext: Sendable {
    /// The device that received the command.
    public let device: MatterDevice
    public let endpoint: EndpointID
    /// The fabric the command came from, or `nil` during commissioning.
    public let fabric: FabricIndex?
    /// `nil` for a command to a group.
    let session: SessionKey?

    /// The value of an attribute of the same endpoint, or `nil` when the endpoint does not have it.
    public nonisolated(nonsending) func value<C: Cluster, Value>(of attribute: Attribute<C, Value>) async -> Value? {
        await device.value(of: attribute, endpoint: endpoint)
    }

    /// Changes an attribute of the same endpoint, and tells the subscribers.
    public nonisolated(nonsending) func set<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, to value: Value
    ) async throws {
        try await device.set(attribute, to: value, endpoint: endpoint)
    }

    /// Records an event of the same endpoint, and tells the subscribers.
    public nonisolated(nonsending) func send<Event: ClusterEvent>(_ event: Event) async throws {
        try await device.send(event, endpoint: endpoint)
    }
}

/// A cluster of a device's endpoint: its attributes and what its commands do.
public struct ClusterServer: Sendable {
    struct AttributeServer: Sendable {
        enum Source: Sendable {
            case stored(TLVValue)
            /// Computed from the device's state.
            case computed(@Sendable (isolated MatterDevice, EndpointID, FabricIndex?) -> TLVValue)
        }

        var source: Source
        var readPrivilege = AccessPrivilege.view
        var writePrivilege: AccessPrivilege?
        /// The value survives a restart.
        var isPersistent = false
        /// Set for a list whose items belong to fabrics: the fields other fabrics must not see.
        var sensitiveFields: Set<UInt8>?
        var validate: @Sendable (TLVValue) throws -> Void = { _ in }
    }

    struct CommandServer: Sendable {
        var responseID: CommandID?
        var privilege: AccessPrivilege
        var isTimed = false
        /// It acts on the sender's fabric, and is refused to a sender without one.
        var isFabricScoped = false
        var perform: @Sendable (TLVValue, CommandContext) async throws -> TLVValue?
    }

    struct EventServer: Sendable {
        var priority: EventPriority
        var readPrivilege: AccessPrivilege
    }

    public let id: ClusterID
    public let revision: UInt16
    /// The feature map.
    let features: UInt32
    /// Why a device can't have this cluster. Its initializer throws it.
    var problem: DeviceDescriptionError?
    var attributes: [AttributeID: AttributeServer] = [:]
    var commands: [CommandID: CommandServer] = [:]
    var events: [EventID: EventServer] = [:]

    /// Describes a cluster, standard or yours.
    ///
    /// ```swift
    /// let server = ClusterServer(Fan.self, revision: 1, features: [.multiSpeed]) { cluster in
    ///     cluster.add(Fan.speed, 0, write: .operate)
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - cluster: its kind. Only its own attributes, commands and events can be added.
    ///   - revision: the revision of its definition.
    ///   - features: the features this device has.
    ///   - build: adds its attributes, its commands and its events.
    public init<C: Cluster>(
        _ cluster: C.Type, revision: UInt16, features: C.Features = [], build: (inout Builder<C>) throws -> Void
    ) rethrows {
        var builder = Builder<C>(revision: revision, features: features)
        try build(&builder)
        self = builder.server
    }

    // The system clusters are described with raw values.

    init(id: ClusterID, revision: UInt16, features: UInt32 = 0) {
        self.id = id
        self.revision = revision
        self.features = features
    }

    mutating func add(_ id: AttributeID, _ value: TLVValue, read: AccessPrivilege = .view) {
        attributes[id] = AttributeServer(source: .stored(value), readPrivilege: read)
    }

    mutating func add(
        _ id: AttributeID, read: AccessPrivilege = .view, sensitive: Set<UInt8>? = nil,
        computed: @escaping @Sendable (isolated MatterDevice, FabricIndex?) -> TLVValue
    ) {
        attributes[id] = AttributeServer(
            source: .computed { device, _, fabric in computed(device, fabric) }, readPrivilege: read,
            sensitiveFields: sensitive)
    }

    mutating func add(_ id: EventID, priority: EventPriority, read: AccessPrivilege = .view) {
        events[id] = EventServer(priority: priority, readPrivilege: read)
    }

    mutating func on(
        _ id: CommandID, response: CommandID? = nil, privilege: AccessPrivilege = .administer, isTimed: Bool = false,
        isFabricScoped: Bool = false,
        perform: @escaping @Sendable (TLVValue, CommandContext) async throws -> TLVValue?
    ) {
        commands[id] = CommandServer(
            responseID: response, privilege: privilege, isTimed: isTimed, isFabricScoped: isFabricScoped,
            perform: perform)
    }

    /// Adds to a cluster what belongs to it, in ``ClusterServer/init(_:revision:features:build:)``.
    public struct Builder<C: Cluster>: Sendable {
        var server: ClusterServer

        init(revision: UInt16, features: C.Features = []) {
            server = ClusterServer(id: C.id, revision: revision, features: features.rawValue)
        }

        /// Adds an attribute.
        ///
        /// - Parameters:
        ///   - attribute: what to add.
        ///   - value: its value until ``MatterDevice/set(_:to:endpoint:)`` or a client changes it.
        ///   - read: the privilege a client needs to read it.
        ///   - write: the privilege a client needs to write it, or `nil` when none can.
        ///   - isPersistent: whether the value survives a restart, in the device's storage.
        ///   - accepts: whether a client may write this value.
        public mutating func add<Value>(
            _ attribute: Attribute<C, Value>, _ value: Value, read: AccessPrivilege = .view,
            write: AccessPrivilege? = nil,
            isPersistent: Bool = false, accepts: @escaping @Sendable (Value) -> Bool = { _ in true }
        ) {
            server.attributes[attribute.id] = AttributeServer(
                source: .stored(value.tlv), readPrivilege: read, writePrivilege: write, isPersistent: isPersistent,
                validate: { value in
                    guard accepts(try Value(tlv: value)) else { throw InteractionStatus.constraintError }
                })
        }

        /// Adds a command.
        ///
        /// `perform` may throw an ``InteractionStatus``, which the client receives.
        public mutating func on<Command: ClusterCommand>(
            _ command: Command.Type, privilege: AccessPrivilege = .operate,
            perform: @escaping @Sendable (Command, CommandContext) async throws -> Command.Response
        ) where Command.Cluster == C {
            server.commands[Command.id] = CommandServer(
                responseID: Command.responseID, privilege: privilege, isTimed: Command.isTimed,
                perform: { fields, context in
                    let decoded: Command
                    do { decoded = try Command(tlv: fields) } catch { throw InteractionStatus.invalidCommand }
                    let response = try await perform(decoded, context)
                    return Command.responseID == nil ? nil : response.tlv
                })
        }

        /// Adds an event, for ``MatterDevice/send(_:endpoint:)``.
        ///
        /// Every fabric's clients can read it, given the privilege: it must not reveal what one fabric does to another.
        ///
        /// - Parameters:
        ///   - event: what to add.
        ///   - read: the privilege a client needs to read it.
        public mutating func add<Event: ClusterEvent>(_ event: Event.Type, read: AccessPrivilege = .view)
        where Event.Cluster == C {
            server.add(Event.id, priority: Event.priority, read: read)
        }
    }

    package func has(_ attribute: AttributeID) -> Bool { attributes[attribute] != nil }
    package func has(_ command: CommandID) -> Bool { commands[command] != nil }

    /// The attributes every cluster has (section 7.13).
    static func isGlobal(_ id: AttributeID) -> Bool {
        [.generatedCommandList, .acceptedCommandList, .attributeList, .featureMap, .clusterRevision].contains(id)
    }

    var allAttributes: [AttributeID] {
        attributes.keys.sorted() + [
            .generatedCommandList, .acceptedCommandList, .attributeList, .featureMap, .clusterRevision,
        ]
    }

    func globalValue(_ id: AttributeID) -> TLVValue {
        switch id {
        case .generatedCommandList: Array(Set(commands.values.compactMap(\.responseID))).sorted().tlv
        case .acceptedCommandList: commands.keys.sorted().tlv
        case .attributeList: allAttributes.tlv
        case .featureMap: features.tlv
        default: revision.tlv
        }
    }
}

/// One function of a device: a light, a sensor…
public struct DeviceEndpoint: Sendable {
    /// From 1. Endpoint 0 is the device itself, and the library provides it.
    public let id: EndpointID
    public let deviceTypes: [Descriptor.DeviceType]
    /// Its clusters. The library adds Descriptor.
    public var clusters: [ClusterServer]

    public init(id: EndpointID, deviceTypes: [Descriptor.DeviceType], clusters: [ClusterServer]) {
        self.id = id
        self.deviceTypes = deviceTypes
        self.clusters = clusters
    }
}

// MARK: Ready-made endpoints

extension DeviceEndpoint {
    /// A light that turns on and off, and is as it was after a restart.
    public static func onOffLight(id: EndpointID, isOn: Bool = false) -> DeviceEndpoint {
        DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0100, revision: 3)],
            clusters: [.identify(type: 2), .groups(), .scenes(), .onOff(isOn: isOn)])
    }

    /// A light with a brightness.
    public static func dimmableLight(id: EndpointID, isOn: Bool = false, level: UInt8 = 254) -> DeviceEndpoint {
        DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0101, revision: 3)],
            clusters: [
                .identify(type: 2), .groups(), .scenes(), .onOff(isOn: isOn), .levelControl(level: level),
            ])
    }

    /// A white light with a brightness, warm or cold.
    ///
    /// - Parameters:
    ///   - id: the endpoint's number.
    ///   - isOn: whether it is on.
    ///   - level: its brightness, from 1 to 254.
    ///   - mireds: its white, a million divided by kelvins.
    ///   - range: the whites it can make, from cold to warm.
    public static func colorTemperatureLight(
        id: EndpointID, isOn: Bool = false, level: UInt8 = 254, mireds: UInt16 = 250,
        range: ClosedRange<UInt16> = 153...500
    ) -> DeviceEndpoint {
        DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x010c, revision: 4)],
            clusters: [
                .identify(type: 2), .groups(), .scenes(), .onOff(isOn: isOn), .levelControl(level: level),
                .colorTemperatureControl(mireds: mireds, range: range),
            ])
    }

    /// A light with a brightness and a color.
    ///
    /// - Parameters:
    ///   - id: the endpoint's number.
    ///   - isOn: whether it is on.
    ///   - level: its brightness, from 1 to 254.
    ///   - color: its color.
    ///   - range: the whites it can make, from cold to warm, in mireds: a million divided by kelvins.
    public static func colorLight(
        id: EndpointID, isOn: Bool = false, level: UInt8 = 254, color: LightColor = .temperature(mireds: 250),
        range: ClosedRange<UInt16> = 153...500
    ) -> DeviceEndpoint {
        DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x010d, revision: 4)],
            clusters: [
                .identify(type: 2), .groups(), .scenes(), .onOff(isOn: isOn), .levelControl(level: level),
                .colorControl(color, range: range),
            ])
    }

    /// A socket that turns on and off.
    public static func plug(id: EndpointID, isOn: Bool = false) -> DeviceEndpoint {
        DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x010a, revision: 4)],
            clusters: [.identify(type: 2), .groups(), .scenes(), .onOff(isOn: isOn)])
    }

    /// - Parameters:
    ///   - id: the endpoint's number.
    ///   - value: `nil` while unknown.
    public static func temperatureSensor(id: EndpointID, value: Temperature? = nil) -> DeviceEndpoint {
        var cluster = ClusterServer.Builder<TemperatureMeasurement>(revision: 4)
        cluster.add(TemperatureMeasurement.measuredValue, value)
        cluster.add(TemperatureMeasurement.minMeasuredValue, nil)
        cluster.add(TemperatureMeasurement.maxMeasuredValue, nil)
        return DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0302, revision: 2)], clusters: [.identify(type: 0), cluster.server])
    }

    /// - Parameters:
    ///   - id: the endpoint's number.
    ///   - value: `nil` while unknown.
    public static func humiditySensor(id: EndpointID, value: Percentage? = nil) -> DeviceEndpoint {
        var cluster = ClusterServer.Builder<HumidityMeasurement>(revision: 3)
        cluster.add(HumidityMeasurement.measuredValue, value)
        cluster.add(HumidityMeasurement.minMeasuredValue, nil)
        cluster.add(HumidityMeasurement.maxMeasuredValue, nil)
        return DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0307, revision: 2)], clusters: [.identify(type: 0), cluster.server])
    }

    /// A door or window sensor.
    public static func contactSensor(id: EndpointID, isClosed: Bool) -> DeviceEndpoint {
        var cluster = ClusterServer.Builder<BooleanState>(revision: 1)
        cluster.add(BooleanState.stateValue, isClosed)
        return DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0015, revision: 2)], clusters: [.identify(type: 0), cluster.server])
    }

    /// A passive infrared presence sensor.
    public static func occupancySensor(id: EndpointID, isOccupied: Bool = false) -> DeviceEndpoint {
        var cluster = ClusterServer.Builder<OccupancySensing>(revision: 5, features: [.passiveInfrared])
        cluster.add(OccupancySensing.occupancy, isOccupied ? 1 : 0)
        cluster.add(OccupancySensing.occupancySensorType, 0)
        cluster.add(OccupancySensing.occupancySensorTypeBitmap, 1)
        return DeviceEndpoint(
            id: id, deviceTypes: [.init(id: 0x0107, revision: 4)], clusters: [.identify(type: 0), cluster.server])
    }
}

extension ClusterServer {
    /// On and off, with the lighting feature: a client can have the light turn off by itself, and choose what it does
    /// after a power cut.
    public static func onOff(isOn: Bool) -> ClusterServer {
        var cluster = ClusterServer.Builder<OnOff>(revision: 6, features: [.lighting])
        cluster.add(OnOff.onOff, isOn, isPersistent: true)
        cluster.add(OnOff.globalSceneControl, true)
        cluster.add(OnOff.onTime, .zero, write: .operate)
        cluster.add(OnOff.offWaitTime, .zero, write: .operate)
        cluster.add(OnOff.startUpOnOff, nil, write: .manage, isPersistent: true, accepts: { $0 ?? 0 <= 2 })
        cluster.on(OnOff.Off.self) { _, context in
            try await context.set(OnOff.onOff, to: false)
            return NoFields()
        }
        cluster.on(OnOff.On.self) { _, context in
            try await context.set(OnOff.onOff, to: true)
            return NoFields()
        }
        cluster.on(OnOff.Toggle.self) { _, context in
            try await context.device.toggle(OnOff.onOff, endpoint: context.endpoint)
            return NoFields()
        }
        cluster.on(OnOff.OffWithEffect.self) { _, context in
            // The effect is up to the device, and this one has none.
            try await context.device.turnOffKeepingScene(context)
            return NoFields()
        }
        cluster.on(OnOff.OnWithRecallGlobalScene.self) { _, context in
            try await context.device.turnOnRecallingScene(context)
            return NoFields()
        }
        cluster.on(OnOff.OnWithTimedOff.self) { command, context in
            guard command.onTime.rawValue < 0xffff, command.offWaitTime.rawValue < 0xffff else {
                throw InteractionStatus.constraintError
            }
            await context.device.turnOn(command, endpoint: context.endpoint)
            try await context.device.save()
            return NoFields()
        }
        return cluster.server
    }

    /// Lets controllers ask the endpoint to show itself. The app does it while ``Identify/identifyTime`` isn't zero, which
    /// is also how it hears of an effect: a blink lasts a second, and a breath fifteen.
    ///
    /// - Parameter type: how the device shows itself: 0 for not at all, 2 for a visible indicator.
    public static func identify(type: UInt8) -> ClusterServer {
        var cluster = ClusterServer.Builder<Identify>(revision: 6)
        cluster.add(Identify.identifyTime, .zero, write: .operate)
        cluster.add(Identify.identifyType, type)
        cluster.on(Identify.Identify.self, privilege: .manage) { command, context in
            await context.device.identify(for: command.time, endpoint: context.endpoint)
            return NoFields()
        }
        cluster.on(Identify.TriggerEffect.self, privilege: .manage) { command, context in
            await context.device.show(command.effect, endpoint: context.endpoint)
            return NoFields()
        }
        return cluster.server
    }

    /// Lets controllers put the endpoint in groups, so that one message reaches them all.
    public static func groups() -> ClusterServer {
        var cluster = ClusterServer.Builder<Groups>(revision: 4, features: [.groupNames])
        cluster.add(Groups.nameSupport, 0x80)
        cluster.on(Groups.AddGroup.self, privilege: .manage) { command, context in
            let status = try await context.device.addGroup(command.group, name: command.name, context: context)
            return Groups.GroupResponse(status: status, group: command.group)
        }
        cluster.on(Groups.ViewGroup.self) { command, context in
            try await context.device.viewGroup(command.group, context: context)
        }
        cluster.on(Groups.GetGroupMembership.self) { command, context in
            let groups = try await context.device.groups(of: context).map(\.id)
            return Groups.GetGroupMembership.Response(
                groups: command.groups.isEmpty ? groups : groups.filter(command.groups.contains))
        }
        cluster.on(Groups.RemoveGroup.self, privilege: .manage) { command, context in
            let status = try await context.device.removeGroup(command.group, context: context)
            return Groups.GroupResponse(status: status, group: command.group)
        }
        cluster.on(Groups.RemoveAllGroups.self, privilege: .manage) { _, context in
            try await context.device.removeAllGroups(context)
            return NoFields()
        }
        cluster.on(Groups.AddGroupIfIdentifying.self, privilege: .manage) { command, context in
            guard await context.value(of: Identify.identifyTime) ?? .zero > .zero else { return NoFields() }
            let status = try await context.device.addGroup(command.group, name: command.name, context: context)
            guard status == .success else { throw status }
            return NoFields()
        }
        return cluster.server
    }

    /// A brightness from 1 to 254, with the lighting feature.
    ///
    /// The device fades by itself: ``MatterDevice/values(of:endpoint:)`` gives each level on the way, up to 50 a second.
    public static func levelControl(level: UInt8) -> ClusterServer {
        var cluster = ClusterServer.Builder<LevelControl>(revision: 6, features: [.onOff, .lighting])
        cluster.add(LevelControl.currentLevel, level, isPersistent: true)
        cluster.add(LevelControl.remainingTime, .zero)
        cluster.add(LevelControl.minLevel, 1)
        cluster.add(LevelControl.maxLevel, 254)
        cluster.add(LevelControl.options, 0, write: .operate, accepts: { $0 < 4 })
        cluster.add(LevelControl.onLevel, nil, write: .operate, accepts: { $0.map { (1...254).contains($0) } ?? true })
        cluster.add(
            LevelControl.startUpCurrentLevel, nil, write: .manage, isPersistent: true, accepts: { $0 ?? 0 <= 254 })

        // Each command has a twin, four numbers further, that also turns the light on or off.
        for changesOnOff in [false, true] {
            func on(
                _ id: CommandID, _ perform: @escaping @Sendable (TLVValue, CommandContext) async throws -> Void
            ) {
                let id = CommandID(rawValue: id.rawValue + (changesOnOff ? 4 : 0))
                cluster.server.on(id, privilege: .operate) { fields, context in
                    do { try await perform(fields, context) } catch is TLVError {
                        throw InteractionStatus.invalidCommand
                    }
                    try await context.device.save()
                    return nil
                }
            }
            on(0x00) { fields, context in
                let command = try LevelControl.MoveToLevel(tlv: fields)
                guard command.level <= 254 else { throw InteractionStatus.constraintError }
                await context.device.moveLevel(
                    .init(
                        target: .level(command.level), duration: command.transitionTime?.duration ?? .zero,
                        changesOnOff: changesOnOff, options: try .init(fields, from: 2)), endpoint: context.endpoint)
            }
            on(0x01) { fields, context in
                let command = try LevelControl.Move(tlv: fields)
                guard command.rate != 0 else { throw InteractionStatus.invalidCommand }
                await context.device.moveLevel(
                    .init(
                        target: .step(command.direction == .up ? 255 : -255), rate: command.rate,
                        changesOnOff: changesOnOff, options: try .init(fields, from: 2)), endpoint: context.endpoint)
            }
            on(0x02) { fields, context in
                let command = try LevelControl.Step(tlv: fields)
                guard command.size > 0 else { throw InteractionStatus.invalidCommand }
                await context.device.moveLevel(
                    .init(
                        target: .step(command.direction == .up ? Int(command.size) : -Int(command.size)),
                        duration: command.transitionTime?.duration ?? .zero, changesOnOff: changesOnOff,
                        options: try .init(fields, from: 3)), endpoint: context.endpoint)
            }
            on(0x03) { fields, context in
                await context.device.stopLevel(
                    try .init(fields, from: 0), changesOnOff: changesOnOff, endpoint: context.endpoint)
            }
        }
        return cluster.server
    }

    /// The warmth of a white light.
    ///
    /// The device fades by itself: ``MatterDevice/colors(endpoint:)`` gives each white on the way.
    ///
    /// - Parameters:
    ///   - mireds: a million divided by kelvins.
    ///   - range: the whites the light can make, from cold to warm.
    public static func colorTemperatureControl(mireds: UInt16, range: ClosedRange<UInt16>) -> ClusterServer {
        colorControl(.temperature(mireds: mireds), range: range, features: [.colorTemperature])
    }

    /// A color, which controllers choose by hue and saturation, by x and y, or by the warmth of a white.
    ///
    /// The device fades by itself: ``MatterDevice/colors(endpoint:)`` gives each color on the way.
    ///
    /// - Parameters:
    ///   - color: the color until a client or the app changes it.
    ///   - range: the whites the light can make, from cold to warm, in mireds.
    public static func colorControl(_ color: LightColor, range: ClosedRange<UInt16>) -> ClusterServer {
        colorControl(color, range: range, features: [.hueAndSaturation, .xy, .colorTemperature])
    }

    private static func colorControl(
        _ color: LightColor, range: ClosedRange<UInt16>, features: ColorControl.Features
    ) -> ClusterServer {
        var cluster = ClusterServer.Builder<ColorControl>(revision: 7, features: features)
        if range.lowerBound == 0 || range.upperBound > 0xfeff { cluster.server.problem = .invalidWhites(range) }
        cluster.add(ColorControl.remainingTime, .zero)
        let isWhiteOnly = features == [.colorTemperature]
        // A light that had colors before an update, and has whites only, must not stay in their mode.
        cluster.add(ColorControl.colorMode, color.mode, isPersistent: !isWhiteOnly)
        cluster.add(ColorControl.enhancedColorMode, color.mode, isPersistent: !isWhiteOnly)
        cluster.add(ColorControl.options, 0, write: .operate, accepts: { $0 < 2 })
        cluster.add(ColorControl.numberOfPrimaries, 0)
        cluster.add(ColorControl.colorCapabilities, UInt16(features.rawValue))
        cluster.add(ColorControl.colorTempPhysicalMinMireds, range.lowerBound)
        cluster.add(ColorControl.colorTempPhysicalMaxMireds, range.upperBound)
        cluster.add(ColorControl.coupleColorTempToLevelMinMireds, range.lowerBound)
        cluster.add(
            ColorControl.startUpColorTemperatureMireds, nil, write: .manage, isPersistent: true,
            accepts: { $0.map { (1...0xfeff).contains($0) } ?? true })
        if case .temperature(let mireds) = color.converted(to: .temperature) {
            cluster.add(
                ColorControl.colorTemperatureMireds, min(max(mireds, range.lowerBound), range.upperBound),
                isPersistent: true)
        }

        /// - Parameter index: where the command's change of options is.
        func on<Command: ClusterCommand>(
            _: Command.Type, options index: UInt8, _ movement: @escaping @Sendable (Command) throws -> ColorMovement
        ) {
            cluster.server.on(Command.id, privilege: .operate) { fields, context in
                let command: Command
                let options: OptionsChange
                do {
                    command = try Command(tlv: fields)
                    options = try OptionsChange(fields, from: index)
                } catch { throw InteractionStatus.invalidCommand }
                await context.device.moveColor(try movement(command), options: options, endpoint: context.endpoint)
                try await context.device.save()
                return nil
            }
        }
        on(ColorControl.StopMoveStep.self, options: 0) { _ in .stop(nil) }
        on(ColorControl.MoveToColorTemperature.self, options: 2) { command in
            try require(command.mireds <= 0xfeff)
            return .change(
                .temperature, [.temperature(.to(Int(command.mireds), try .transition(command.transitionTime)))])
        }
        on(ColorControl.MoveColorTemperature.self, options: 4) { command in
            let limits = try limits(command.minimum, command.maximum, isUp: command.movement == .up)
            guard let rate = try rate(command.movement, command.rate) else { return .stop(.temperature) }
            return .change(.temperature, [.temperature(.at(rate), in: limits)])
        }
        on(ColorControl.StepColorTemperature.self, options: 5) { command in
            let limits = try limits(command.minimum, command.maximum, isUp: command.direction == .up)
            let step = try step(command.direction, command.size)
            return .change(
                .temperature, [.temperature(.by(step, try .transition(command.transitionTime)), in: limits)])
        }
        guard !isWhiteOnly else { return cluster.server }

        if case .hue(let hue, let saturation) = color.converted(to: .hueAndSaturation) {
            cluster.add(ColorControl.currentHue, min(hue, 254), isPersistent: true)
            cluster.add(ColorControl.currentSaturation, min(saturation, 254), isPersistent: true)
        }
        if case .xy(let x, let y) = color.converted(to: .xy) {
            cluster.add(ColorControl.currentX, min(x, 0xfeff), isPersistent: true)
            cluster.add(ColorControl.currentY, min(y, 0xfeff), isPersistent: true)
        }
        on(ColorControl.MoveToHue.self, options: 3) { command in
            try require(command.hue <= 254)
            let duration = try Duration.transition(command.transitionTime)
            return .change(.hueAndSaturation, [.hue(.toHue(Int(command.hue), command.direction, duration))])
        }
        on(ColorControl.MoveHue.self, options: 2) { command in
            guard let rate = try rate(command.movement, command.rate) else { return .stop(.hueAndSaturation) }
            return .change(.hueAndSaturation, [.hue(.at(rate))])
        }
        on(ColorControl.StepHue.self, options: 3) { command in
            let step = try step(command.direction, command.size)
            return .change(.hueAndSaturation, [.hue(.by(step, command.transitionTime.duration))])
        }
        on(ColorControl.MoveToSaturation.self, options: 2) { command in
            try require(command.saturation <= 254)
            let duration = try Duration.transition(command.transitionTime)
            return .change(.hueAndSaturation, [.saturation(.to(Int(command.saturation), duration))])
        }
        on(ColorControl.MoveSaturation.self, options: 2) { command in
            guard let rate = try rate(command.movement, command.rate) else { return .stop(.hueAndSaturation) }
            return .change(.hueAndSaturation, [.saturation(.at(rate))])
        }
        on(ColorControl.StepSaturation.self, options: 3) { command in
            let step = try step(command.direction, command.size)
            return .change(.hueAndSaturation, [.saturation(.by(step, command.transitionTime.duration))])
        }
        on(ColorControl.MoveToHueAndSaturation.self, options: 3) { command in
            try require(command.hue <= 254 && command.saturation <= 254)
            let duration = try Duration.transition(command.transitionTime)
            return .change(
                .hueAndSaturation,
                [
                    .hue(.toHue(Int(command.hue), .shortest, duration)),
                    .saturation(.to(Int(command.saturation), duration)),
                ])
        }
        on(ColorControl.MoveToColor.self, options: 3) { command in
            try require(command.x <= 0xfeff && command.y <= 0xfeff)
            let duration = try Duration.transition(command.transitionTime)
            return .change(.xy, [.x(.to(Int(command.x), duration)), .y(.to(Int(command.y), duration))])
        }
        on(ColorControl.MoveColor.self, options: 2) { command in
            guard command.rateX != 0 || command.rateY != 0 else { return .stop(nil) }
            return .change(.xy, [.x(.at(Int(command.rateX))), .y(.at(Int(command.rateY)))])
        }
        on(ColorControl.StepColor.self, options: 3) { command in
            guard command.x != 0 || command.y != 0 else { throw InteractionStatus.invalidCommand }
            let duration = try Duration.transition(command.transitionTime)
            return .change(.xy, [.x(.by(Int(command.x), duration)), .y(.by(Int(command.y), duration))])
        }
        return cluster.server
    }
}

// What the color commands have in common.

private func require(_ condition: Bool) throws {
    guard condition else { throw InteractionStatus.constraintError }
}

/// Returns `nil` to stop.
private func rate(_ movement: ColorControl.Movement, _ rate: some UnsignedInteger) throws -> Int? {
    guard movement != .stop else { return nil }
    guard rate > 0 else { throw InteractionStatus.invalidCommand }
    return movement == .up ? Int(rate) : -Int(rate)
}

private func step(_ direction: ColorControl.Direction, _ size: some UnsignedInteger) throws -> Int {
    guard size > 0 else { throw InteractionStatus.invalidCommand }
    return direction == .up ? Int(size) : -Int(size)
}

/// Only the limit ahead counts, and 0 stands for none.
private func limits(_ minimum: UInt16, _ maximum: UInt16, isUp: Bool) throws -> ClosedRange<Int> {
    try require(minimum <= 0xfeff && maximum <= 0xfeff && (minimum == 0 || maximum == 0 || minimum <= maximum))
    return isUp ? 0...(maximum == 0 ? 0xfeff : Int(maximum)) : Int(minimum)...0xfeff
}

extension Duration {
    fileprivate static func transition(_ time: TenthsOfSecond) throws -> Duration {
        try require(time.rawValue < 0xffff)
        return time.duration
    }
}
