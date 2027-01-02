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

    /// The command has its effect on a light that is off.
    static let evenWhenOff = OptionsChange(mask: 1, values: 1)

    private init(mask: UInt8, values: UInt8) {
        self.mask = mask
        self.values = values
    }

    func applied(to options: UInt8) -> UInt8 { options & ~mask | values & mask }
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

    /// A way for the endpoint to show itself.
    public struct Effect: ClusterEnumeration {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        /// Once.
        public static let blink = Self(rawValue: 0)
        /// For 15 seconds.
        public static let breathe = Self(rawValue: 1)
        /// As for something that went well.
        public static let okay = Self(rawValue: 2)
        public static let channelChange = Self(rawValue: 11)
        /// Ends the effect under way, without cutting it short.
        public static let finish = Self(rawValue: 254)
        /// Stops the effect under way, at once.
        public static let stop = Self(rawValue: 255)
    }

    /// Makes the endpoint show itself with an effect, such as a blink.
    public struct TriggerEffect: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = Matter.Identify
        public static let id: CommandID = 0x40
        public var effect: Effect

        public init(_ effect: Effect) { self.effect = effect }
        public var tlv: TLVValue { .fields([0: effect.tlv, 1: .uint(0)]) }
        public init(tlv: TLVValue) throws(TLVError) { effect = try Effect(tlv: tlv.field(0)) }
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
    static let capabilityMinima = Attribute<TLVValue>(0x0013)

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
