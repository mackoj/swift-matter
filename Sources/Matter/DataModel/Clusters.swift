/// On/Off (application cluster specification, section 1.5).
public enum OnOff: Cluster {
    public static let id: ClusterID = 0x0006

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The light can turn off by itself, and start as its owner chose.
        public static let lighting = Self(rawValue: 1 << 0)
        /// The device looks off when it is, panel and all.
        public static let deadFrontBehavior = Self(rawValue: 1 << 1)
        /// It can only be turned off from a distance.
        public static let offOnly = Self(rawValue: 1 << 2)
    }

    public static let onOff = Attribute<Bool>(0x0000)
    /// Whether the next ``OffWithEffect`` stores the scene.
    public static let globalSceneControl = Attribute<Bool>(0x4000)
    /// How long until the light turns off, or zero for never.
    public static let onTime = Attribute<TenthsOfSecond>(0x4001)
    /// How long ``OnWithTimedOff`` leaves the light off.
    public static let offWaitTime = Attribute<TenthsOfSecond>(0x4002)
    /// After a power cut: 0 for off, 1 for on, 2 for the contrary of before, `nil` for the same as before.
    public static let startUpOnOff = Attribute<UInt8?>(0x4003)

    /// Turns it off.
    public struct Off: FieldlessCommand {
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x00
        public init() {}
    }
    /// Turns it on.
    public struct On: FieldlessCommand {
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x01
        public init() {}
    }
    /// Turns it off if it is on, and on if it is off.
    public struct Toggle: FieldlessCommand {
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x02
        public init() {}
    }

    /// Turns the light off, in a way of its own if it has one.
    public struct OffWithEffect: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x40
        /// 0 to fade, 1 to brighten first, as a light bulb that dies.
        public var effect: UInt8
        public var variant: UInt8

        public init(effect: UInt8 = 0, variant: UInt8 = 0) {
            self.effect = effect
            self.variant = variant
        }
        public var tlv: TLVValue { .fields([0: effect.tlv, 1: variant.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            effect = try tlv.field(0).unsigned()
            variant = try tlv.field(1).unsigned()
        }
    }

    /// Turns the light on as it was before ``OffWithEffect``.
    public struct OnWithRecallGlobalScene: FieldlessCommand {
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x41
        public init() {}
    }

    /// Turns the light on for a while, as a presence sensor does.
    public struct OnWithTimedOff: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = OnOff
        public static let id: CommandID = 0x42
        /// Does nothing to a light that is off.
        public var onlyWhenOn: Bool
        public var onTime: TenthsOfSecond
        /// How long the same command leaves the light off once it turned off.
        public var offWaitTime: TenthsOfSecond

        public init(onTime: TenthsOfSecond, offWaitTime: TenthsOfSecond = .zero, onlyWhenOn: Bool = false) {
            self.onTime = onTime
            self.offWaitTime = offWaitTime
            self.onlyWhenOn = onlyWhenOn
        }
        public var tlv: TLVValue { .fields([0: .uint(onlyWhenOn ? 1 : 0), 1: onTime.tlv, 2: offWaitTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            onlyWhenOn = try tlv.field(0).unsigned(UInt8.self) & 1 != 0
            onTime = try TenthsOfSecond(tlv: tlv.field(1))
            offWaitTime = try TenthsOfSecond(tlv: tlv.field(2))
        }
    }
}

/// Groups (application cluster specification, section 1.3): the groups an endpoint is in. `MatterGroups` does all it takes
/// to command one.
public enum Groups: Cluster {
    public static let id: ClusterID = 0x0004

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The device keeps the names of its groups.
        public static let groupNames = Self(rawValue: 1 << 0)
    }

    /// Bit 7 is set when the device keeps the names.
    public static let nameSupport = Attribute<UInt8>(0x0000)

    /// The answer about one group.
    public struct GroupResponse: TLVConvertible {
        public var status: InteractionStatus
        public var group: GroupID

        public init(status: InteractionStatus, group: GroupID) {
            self.status = status
            self.group = group
        }
        public var tlv: TLVValue { .fields([0: status.rawValue.tlv, 1: group.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            status = InteractionStatus(rawValue: try tlv.field(0).unsigned())
            group = try GroupID(tlv: tlv.field(1))
        }
    }

    /// Adds the endpoint to a group, whose key the device must have.
    public struct AddGroup: ClusterCommand {
        public typealias Response = GroupResponse
        public typealias Cluster = Groups
        public static let id: CommandID = 0x00
        public static let responseID: CommandID? = 0x00
        public var group: GroupID
        /// 16 bytes at most.
        public var name: String

        public init(group: GroupID, name: String = "") {
            self.group = group
            self.name = name
        }
        public var tlv: TLVValue { .fields([0: group.tlv, 1: name.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            group = try GroupID(tlv: tlv.field(0))
            name = try tlv.field(1).text()
        }
    }

    /// Asks for the name of a group.
    public struct ViewGroup: ClusterCommand {
        public typealias Cluster = Groups
        public static let id: CommandID = 0x01
        public static let responseID: CommandID? = 0x01
        public var group: GroupID

        public init(group: GroupID) { self.group = group }
        public var tlv: TLVValue { .fields([0: group.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { group = try GroupID(tlv: tlv.field(0)) }

        /// The name of the group, empty when the device keeps none.
        public struct Response: TLVConvertible {
            public var status: InteractionStatus
            public var group: GroupID
            public var name: String

            public init(status: InteractionStatus, group: GroupID, name: String) {
                self.status = status
                self.group = group
                self.name = name
            }
            public var tlv: TLVValue { .fields([0: status.rawValue.tlv, 1: group.tlv, 2: name.tlv]) }
            public init(tlv: TLVValue) throws(TLVError) {
                status = InteractionStatus(rawValue: try tlv.field(0).unsigned())
                group = try GroupID(tlv: tlv.field(1))
                name = try tlv.field(2).text()
            }
        }
    }

    /// Asks which of some groups the endpoint is in.
    public struct GetGroupMembership: ClusterCommand {
        public typealias Cluster = Groups
        public static let id: CommandID = 0x02
        public static let responseID: CommandID? = 0x02
        /// Empty for every group.
        public var groups: [GroupID]

        public init(groups: [GroupID] = []) { self.groups = groups }
        public var tlv: TLVValue { .fields([0: groups.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { groups = try [GroupID](tlv: tlv.field(0)) }

        /// The groups the endpoint is in, among those asked for.
        public struct Response: TLVConvertible {
            /// How many more groups there is room for, or `nil` when the device does not tell.
            public var capacity: UInt8?
            public var groups: [GroupID]

            public init(capacity: UInt8? = nil, groups: [GroupID]) {
                self.capacity = capacity
                self.groups = groups
            }
            public var tlv: TLVValue { .fields([0: capacity.tlv, 1: groups.tlv]) }
            public init(tlv: TLVValue) throws(TLVError) {
                capacity = try UInt8?(tlv: tlv.field(0))
                groups = try [GroupID](tlv: tlv.field(1))
            }
        }
    }

    /// Takes the endpoint out of a group.
    public struct RemoveGroup: ClusterCommand {
        public typealias Response = GroupResponse
        public typealias Cluster = Groups
        public static let id: CommandID = 0x03
        public static let responseID: CommandID? = 0x03
        public var group: GroupID

        public init(group: GroupID) { self.group = group }
        public var tlv: TLVValue { .fields([0: group.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { group = try GroupID(tlv: tlv.field(0)) }
    }

    /// Takes the endpoint out of every group.
    public struct RemoveAllGroups: FieldlessCommand {
        public typealias Cluster = Groups
        public static let id: CommandID = 0x04
        public init() {}
    }

    /// Adds the endpoint to a group if it is showing which one it is.
    public struct AddGroupIfIdentifying: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = Groups
        public static let id: CommandID = 0x05
        public var group: GroupID
        /// 16 bytes at most.
        public var name: String

        public init(group: GroupID, name: String = "") {
            self.group = group
            self.name = name
        }
        public var tlv: TLVValue { .fields([0: group.tlv, 1: name.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            group = try GroupID(tlv: tlv.field(0))
            name = try tlv.field(1).text()
        }
    }
}

/// What a command changes for itself in the options of Level Control or Color Control.
struct OptionsChange {
    var mask: UInt8
    var values: UInt8

    /// - Parameters:
    ///   - fields: the command's.
    ///   - index: where the mask is. The values follow.
    init(_ fields: TLVValue, from index: UInt8) throws(TLVError) {
        mask = try fields[index]?.unsigned() ?? 0
        values = try fields[index + 1]?.unsigned() ?? 0
    }

    func applied(to options: UInt8) -> UInt8 { options & ~mask | values & mask }
}

/// Level Control (application cluster specification, section 1.6): a light's brightness, from 1 to 254.
public enum LevelControl: Cluster {
    public static let id: ClusterID = 0x0008

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The level depends on whether the device is on.
        public static let onOff = Self(rawValue: 1 << 0)
        /// The level is a brightness, from 1 to 254.
        public static let lighting = Self(rawValue: 1 << 1)
        /// The level can be a frequency.
        public static let frequency = Self(rawValue: 1 << 2)
    }

    public static let currentLevel = Attribute<UInt8?>(0x0000)
    /// How long until the end of the change under way.
    public static let remainingTime = Attribute<TenthsOfSecond>(0x0001)
    public static let minLevel = Attribute<UInt8>(0x0002)
    public static let maxLevel = Attribute<UInt8>(0x0003)
    public static let options = Attribute<UInt8>(0x000f)
    /// The level of a light that turns on, or `nil` for the same as before.
    public static let onLevel = Attribute<UInt8?>(0x0011)
    /// The level after a power cut, 0 for the lowest, or `nil` for the same as before.
    public static let startUpCurrentLevel = Attribute<UInt8?>(0x4000)

    /// The fields that every movement shares.
    private static func fields(_ first: UInt8, _ transition: TenthsOfSecond?) -> TLVValue {
        .fields([0: .uint(UInt64(first)), 1: transition.tlv, 2: .uint(0), 3: .uint(0)])
    }

    /// Changes the level of a light that is on.
    public struct MoveToLevel: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x00
        public var level: UInt8
        /// `nil` for the device's own pace.
        public var transitionTime: TenthsOfSecond?

        public init(level: UInt8, transitionTime: TenthsOfSecond? = nil) {
            self.level = level
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { LevelControl.fields(level, transitionTime) }
        public init(tlv: TLVValue) throws(TLVError) {
            level = try tlv.field(0).unsigned()
            transitionTime = try .init(tlv: tlv[1] ?? .null)
        }
    }

    /// Changes the level, and turns the light on, or off at the lowest level.
    public struct MoveToLevelWithOnOff: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x04
        public var level: UInt8
        /// `nil` for the device's own pace.
        public var transitionTime: TenthsOfSecond?

        public init(level: UInt8, transitionTime: TenthsOfSecond? = nil) {
            self.level = level
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { LevelControl.fields(level, transitionTime) }
        public init(tlv: TLVValue) throws(TLVError) {
            level = try tlv.field(0).unsigned()
            transitionTime = try .init(tlv: tlv[1] ?? .null)
        }
    }

    /// Which way the level goes.
    public enum Direction: UInt8, TLVConvertible {
        case up = 0
        case down = 1

        public var tlv: TLVValue { .uint(UInt64(rawValue)) }
        public init(tlv: TLVValue) throws(TLVError) {
            guard let direction = Direction(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
            self = direction
        }
    }

    /// Changes the level of a light that is on until it ends or ``Stop``.
    public struct Move: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x01
        public var direction: Direction
        /// Levels a second, from 1, or `nil` for the device's own pace.
        public var rate: UInt8?

        public init(_ direction: Direction, rate: UInt8? = nil) {
            self.direction = direction
            self.rate = rate
        }
        public var tlv: TLVValue { .fields([0: direction.tlv, 1: rate.tlv, 2: .uint(0), 3: .uint(0)]) }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            rate = try .init(tlv: tlv[1] ?? .null)
        }
    }

    /// Changes the level of a light that is on by some amount.
    public struct Step: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x02
        public var direction: Direction
        /// From 1.
        public var size: UInt8
        /// `nil` for the device's own pace.
        public var transitionTime: TenthsOfSecond?

        public init(_ direction: Direction, size: UInt8, transitionTime: TenthsOfSecond? = nil) {
            self.direction = direction
            self.size = size
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue {
            .fields([0: direction.tlv, 1: size.tlv, 2: transitionTime.tlv, 3: .uint(0), 4: .uint(0)])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            size = try tlv.field(1).unsigned()
            transitionTime = try .init(tlv: tlv[2] ?? .null)
        }
    }

    /// Leaves the light as bright as it is.
    public struct Stop: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x03

        public init() {}
        public var tlv: TLVValue { .fields([0: .uint(0), 1: .uint(0)]) }
        public init(tlv: TLVValue) {}
    }

    /// Changes the level and turns the light on, or off at the lowest level, until it ends or ``StopWithOnOff``.
    public struct MoveWithOnOff: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x05
        public var direction: Direction
        /// Levels a second, from 1, or `nil` for the device's own pace.
        public var rate: UInt8?

        public init(_ direction: Direction, rate: UInt8? = nil) {
            self.direction = direction
            self.rate = rate
        }
        public var tlv: TLVValue { .fields([0: direction.tlv, 1: rate.tlv, 2: .uint(0), 3: .uint(0)]) }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            rate = try .init(tlv: tlv[1] ?? .null)
        }
    }

    /// Changes the level and turns the light on, or off at the lowest level, by some amount.
    public struct StepWithOnOff: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x06
        public var direction: Direction
        /// From 1.
        public var size: UInt8
        /// `nil` for the device's own pace.
        public var transitionTime: TenthsOfSecond?

        public init(_ direction: Direction, size: UInt8, transitionTime: TenthsOfSecond? = nil) {
            self.direction = direction
            self.size = size
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue {
            .fields([0: direction.tlv, 1: size.tlv, 2: transitionTime.tlv, 3: .uint(0), 4: .uint(0)])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            size = try tlv.field(1).unsigned()
            transitionTime = try .init(tlv: tlv[2] ?? .null)
        }
    }

    /// Leaves the light as bright as it is, even one that is off.
    public struct StopWithOnOff: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = LevelControl
        public static let id: CommandID = 0x07

        public init() {}
        public var tlv: TLVValue { .fields([0: .uint(0), 1: .uint(0)]) }
        public init(tlv: TLVValue) {}
    }
}

/// Identify (application cluster specification, section 1.2): the device shows which one it is.
public enum Identify: Cluster {
    public static let id: ClusterID = 0x0003
    /// The time left.
    public static let identifyTime = Attribute<WholeSeconds>(0x0000)
    public static let identifyType = Attribute<UInt8>(0x0001)

    /// Makes the endpoint show itself for a while, or stop.
    public struct Identify: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = Matter.Identify
        public static let id: CommandID = 0x00
        /// Zero stops.
        public var time: WholeSeconds

        public init(time: WholeSeconds) { self.time = time }
        public var tlv: TLVValue { .fields([0: time.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { time = try WholeSeconds(tlv: tlv.field(0)) }
    }
}

/// Temperature Measurement (application cluster specification, section 2.3).
public enum TemperatureMeasurement: Cluster {
    public static let id: ClusterID = 0x0402
    /// `nil` while unknown.
    public static let measuredValue = Attribute<Temperature?>(0x0000)
    public static let minMeasuredValue = Attribute<Temperature?>(0x0001)
    public static let maxMeasuredValue = Attribute<Temperature?>(0x0002)
}

/// Relative Humidity Measurement (application cluster specification, section 2.6).
public enum HumidityMeasurement: Cluster {
    public static let id: ClusterID = 0x0405
    /// `nil` while unknown.
    public static let measuredValue = Attribute<Percentage?>(0x0000)
    public static let minMeasuredValue = Attribute<Percentage?>(0x0001)
    public static let maxMeasuredValue = Attribute<Percentage?>(0x0002)
}

/// Boolean State (application cluster specification, section 1.7): for a contact sensor, `true` is closed.
public enum BooleanState: Cluster {
    public static let id: ClusterID = 0x0045

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The device sends an event for each change.
        public static let changeEvent = Self(rawValue: 1 << 0)
    }

    public static let stateValue = Attribute<Bool>(0x0000)
}

/// Occupancy Sensing (application cluster specification, section 2.7).
public enum OccupancySensing: Cluster {
    public static let id: ClusterID = 0x0406

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static let other = Self(rawValue: 1 << 0)
        public static let passiveInfrared = Self(rawValue: 1 << 1)
        public static let ultrasonic = Self(rawValue: 1 << 2)
        public static let physicalContact = Self(rawValue: 1 << 3)
        public static let activeInfrared = Self(rawValue: 1 << 4)
        public static let radar = Self(rawValue: 1 << 5)
        public static let rfSensing = Self(rawValue: 1 << 6)
        public static let vision = Self(rawValue: 1 << 7)
        /// The device tells how likely a presence is soon.
        public static let prediction = Self(rawValue: 1 << 8)
        /// The device sends an event for each change.
        public static let occupancyEvent = Self(rawValue: 1 << 9)
    }

    /// Bit 0 is set while someone is there.
    public static let occupancy = Attribute<UInt8>(0x0000)
    public static let occupancySensorType = Attribute<UInt8>(0x0001)
    public static let occupancySensorTypeBitmap = Attribute<UInt8>(0x0002)
}

/// Descriptor (core specification, section 9.5): what an endpoint is made of.
public enum Descriptor: Cluster {
    public static let id: ClusterID = 0x001d

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The device tells its alike endpoints apart with tags.
        public static let tagList = Self(rawValue: 1 << 0)
    }

    public static let deviceTypes = Attribute<[DeviceType]>(0x0000)
    public static let serverClusters = Attribute<[ClusterID]>(0x0001)
    public static let clientClusters = Attribute<[ClusterID]>(0x0002)
    public static let parts = Attribute<[EndpointID]>(0x0003)
    public static let tags = Attribute<[Tag]>(0x0004)

    /// What tells an endpoint apart from its likes, out of the specification's lists: the namespace 8 is about
    /// positions for instance, and its tag 0 is the left.
    public struct Tag: TLVConvertible {
        /// Whose namespace it is, or `nil` for one of the specification.
        public var manufacturer: VendorID?
        public var namespace: UInt8
        public var tag: UInt8
        /// Words to show, if the maker gave some.
        public var label: String?

        public init(namespace: UInt8, tag: UInt8, manufacturer: VendorID? = nil, label: String? = nil) {
            self.manufacturer = manufacturer
            self.namespace = namespace
            self.tag = tag
            self.label = label
        }
        public var tlv: TLVValue {
            .fields([0: manufacturer.tlv, 1: namespace.tlv, 2: tag.tlv, 3: label?.tlv])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            manufacturer = try .init(tlv: tlv[0] ?? .null)
            namespace = try tlv.field(1).unsigned()
            tag = try tlv.field(2).unsigned()
            label = try .init(tlv: tlv[3] ?? .null)
        }
    }

    /// What an endpoint is, such as a dimmable light, and the revision of its definition.
    public struct DeviceType: TLVConvertible {
        public var id: DeviceTypeID
        public var revision: UInt16

        public init(id: DeviceTypeID, revision: UInt16) {
            self.id = id
            self.revision = revision
        }
        public var tlv: TLVValue { .fields([0: id.tlv, 1: revision.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            id = try DeviceTypeID(tlv: tlv.field(0))
            revision = try tlv.field(1).unsigned()
        }
    }
}

/// Basic Information (core specification, section 11.1).
public enum BasicInformation: Cluster {
    public static let id: ClusterID = 0x0028
    public static let vendorName = Attribute<String>(0x0001)
    public static let vendorID = Attribute<VendorID>(0x0002)
    public static let productName = Attribute<String>(0x0003)
    public static let productID = Attribute<ProductID>(0x0004)
    /// The user's name for the node.
    public static let nodeLabel = Attribute<String>(0x0005)
    /// A country code, or `XX`.
    public static let location = Attribute<String>(0x0006)
    public static let hardwareVersion = Attribute<UInt16>(0x0007)
    public static let softwareVersion = Attribute<UInt32>(0x0009)
    public static let softwareVersionString = Attribute<String>(0x000a)
    public static let serialNumber = Attribute<String>(0x000f)

    /// The node started.
    public struct StartUp: ClusterEvent {
        public typealias Cluster = BasicInformation
        public static let id: EventID = 0x00
        public static let priority = EventPriority.critical
        public var softwareVersion: UInt32

        public init(softwareVersion: UInt32) { self.softwareVersion = softwareVersion }
        public var tlv: TLVValue { .fields([0: softwareVersion.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { softwareVersion = try tlv.field(0).unsigned() }
    }

    /// The node is about to stop.
    public struct ShutDown: ClusterEvent {
        public typealias Cluster = BasicInformation
        public static let id: EventID = 0x01
        public static let priority = EventPriority.critical

        public init() {}
        public var tlv: TLVValue { .structure([]) }
        public init(tlv: TLVValue) {}
    }

    /// The node leaves a fabric.
    public struct Leave: ClusterEvent {
        public typealias Cluster = BasicInformation
        public static let id: EventID = 0x02
        public static let priority = EventPriority.info
        public var fabric: FabricIndex

        public init(fabric: FabricIndex) { self.fabric = fabric }
        public var tlv: TLVValue { .fields([0: fabric.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { fabric = try FabricIndex(tlv: tlv.field(0)) }
    }
}
