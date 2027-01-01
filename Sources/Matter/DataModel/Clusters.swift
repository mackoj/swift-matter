/// On/Off (application cluster specification, section 1.5).
public enum OnOff {
    public static let id: ClusterID = 0x0006
    public static let onOff = Attribute<Bool>(id, 0x0000)

    public struct Off: FieldlessCommand {
        public static let cluster = OnOff.id
        public static let id: CommandID = 0x00
        public init() {}
    }
    public struct On: FieldlessCommand {
        public static let cluster = OnOff.id
        public static let id: CommandID = 0x01
        public init() {}
    }
    public struct Toggle: FieldlessCommand {
        public static let cluster = OnOff.id
        public static let id: CommandID = 0x02
        public init() {}
    }
}

/// Groups (application cluster specification, section 1.3): the groups an endpoint is in. `MatterGroups` does all it takes
/// to command one.
public enum Groups {
    public static let id: ClusterID = 0x0004
    /// Bit 7 is set when the device keeps the names.
    public static let nameSupport = Attribute<UInt8>(id, 0x0000)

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
        public static let cluster = Groups.id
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

    public struct ViewGroup: ClusterCommand {
        public static let cluster = Groups.id
        public static let id: CommandID = 0x01
        public static let responseID: CommandID? = 0x01
        public var group: GroupID

        public init(group: GroupID) { self.group = group }
        public var tlv: TLVValue { .fields([0: group.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { group = try GroupID(tlv: tlv.field(0)) }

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
        public static let cluster = Groups.id
        public static let id: CommandID = 0x02
        public static let responseID: CommandID? = 0x02
        /// Empty for every group.
        public var groups: [GroupID]

        public init(groups: [GroupID] = []) { self.groups = groups }
        public var tlv: TLVValue { .fields([0: groups.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { groups = try [GroupID](tlv: tlv.field(0)) }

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

    public struct RemoveGroup: ClusterCommand {
        public typealias Response = GroupResponse
        public static let cluster = Groups.id
        public static let id: CommandID = 0x03
        public static let responseID: CommandID? = 0x03
        public var group: GroupID

        public init(group: GroupID) { self.group = group }
        public var tlv: TLVValue { .fields([0: group.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { group = try GroupID(tlv: tlv.field(0)) }
    }

    public struct RemoveAllGroups: FieldlessCommand {
        public static let cluster = Groups.id
        public static let id: CommandID = 0x04
        public init() {}
    }

    /// Adds the endpoint to a group if it is showing which one it is.
    public struct AddGroupIfIdentifying: ClusterCommand {
        public typealias Response = NoFields
        public static let cluster = Groups.id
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

/// Level Control (application cluster specification, section 1.6): a light's brightness, from 1 to 254.
public enum LevelControl {
    public static let id: ClusterID = 0x0008
    public static let currentLevel = Attribute<UInt8?>(id, 0x0000)
    public static let minLevel = Attribute<UInt8>(id, 0x0002)
    public static let maxLevel = Attribute<UInt8>(id, 0x0003)
    public static let options = Attribute<UInt8>(id, 0x000f)
    public static let onLevel = Attribute<UInt8?>(id, 0x0011)

    /// The fields that every movement shares.
    private static func fields(_ first: UInt8, _ transition: UInt16?) -> TLVValue {
        .fields([0: .uint(UInt64(first)), 1: transition.tlv, 2: .uint(0), 3: .uint(0)])
    }

    /// Changes the level of a light that is on.
    public struct MoveToLevel: ClusterCommand {
        public typealias Response = NoFields
        public static let cluster = LevelControl.id
        public static let id: CommandID = 0x00
        public var level: UInt8
        /// Tenths of a second, or `nil` for the device's own pace.
        public var transitionTime: UInt16?

        public init(level: UInt8, transitionTime: UInt16? = nil) {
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
        public static let cluster = LevelControl.id
        public static let id: CommandID = 0x04
        public var level: UInt8
        /// Tenths of a second, or `nil` for the device's own pace.
        public var transitionTime: UInt16?

        public init(level: UInt8, transitionTime: UInt16? = nil) {
            self.level = level
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { LevelControl.fields(level, transitionTime) }
        public init(tlv: TLVValue) throws(TLVError) {
            level = try tlv.field(0).unsigned()
            transitionTime = try .init(tlv: tlv[1] ?? .null)
        }
    }
}

/// Identify (application cluster specification, section 1.2): the device shows which one it is.
public enum Identify {
    public static let id: ClusterID = 0x0003
    /// Seconds left.
    public static let identifyTime = Attribute<UInt16>(id, 0x0000)
    public static let identifyType = Attribute<UInt8>(id, 0x0001)

    public struct Identify: ClusterCommand {
        public typealias Response = NoFields
        public static let cluster = Matter.Identify.id
        public static let id: CommandID = 0x00
        /// Seconds. Zero stops.
        public var time: UInt16

        public init(time: UInt16) { self.time = time }
        public var tlv: TLVValue { .fields([0: time.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { time = try tlv.field(0).unsigned() }
    }
}

/// Temperature Measurement (application cluster specification, section 2.3), in hundredths of a degree Celsius.
public enum TemperatureMeasurement {
    public static let id: ClusterID = 0x0402
    /// `nil` while unknown.
    public static let measuredValue = Attribute<Int16?>(id, 0x0000)
    public static let minMeasuredValue = Attribute<Int16?>(id, 0x0001)
    public static let maxMeasuredValue = Attribute<Int16?>(id, 0x0002)
}

/// Relative Humidity Measurement (application cluster specification, section 2.6), in hundredths of a percent.
public enum HumidityMeasurement {
    public static let id: ClusterID = 0x0405
    /// `nil` while unknown.
    public static let measuredValue = Attribute<UInt16?>(id, 0x0000)
    public static let minMeasuredValue = Attribute<UInt16?>(id, 0x0001)
    public static let maxMeasuredValue = Attribute<UInt16?>(id, 0x0002)
}

/// Boolean State (application cluster specification, section 1.7): for a contact sensor, `true` is closed.
public enum BooleanState {
    public static let id: ClusterID = 0x0045
    public static let stateValue = Attribute<Bool>(id, 0x0000)
}

/// Occupancy Sensing (application cluster specification, section 2.7).
public enum OccupancySensing {
    public static let id: ClusterID = 0x0406
    /// Bit 0 is set while someone is there.
    public static let occupancy = Attribute<UInt8>(id, 0x0000)
    public static let occupancySensorType = Attribute<UInt8>(id, 0x0001)
    public static let occupancySensorTypeBitmap = Attribute<UInt8>(id, 0x0002)
}

/// Descriptor (core specification, section 9.5): what an endpoint is made of.
public enum Descriptor {
    public static let id: ClusterID = 0x001d
    public static let deviceTypes = Attribute<[DeviceType]>(id, 0x0000)
    public static let serverClusters = Attribute<[ClusterID]>(id, 0x0001)
    public static let clientClusters = Attribute<[ClusterID]>(id, 0x0002)
    public static let parts = Attribute<[EndpointID]>(id, 0x0003)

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
public enum BasicInformation {
    public static let id: ClusterID = 0x0028
    public static let vendorName = Attribute<String>(id, 0x0001)
    public static let vendorID = Attribute<VendorID>(id, 0x0002)
    public static let productName = Attribute<String>(id, 0x0003)
    public static let productID = Attribute<ProductID>(id, 0x0004)
    /// The user's name for the node.
    public static let nodeLabel = Attribute<String>(id, 0x0005)
    /// A country code, or `XX`.
    public static let location = Attribute<String>(id, 0x0006)
    public static let hardwareVersion = Attribute<UInt16>(id, 0x0007)
    public static let softwareVersion = Attribute<UInt32>(id, 0x0009)
    public static let softwareVersionString = Attribute<String>(id, 0x000a)
    public static let serialNumber = Attribute<String>(id, 0x000f)

    /// The node started.
    public struct StartUp: ClusterEvent {
        public static let cluster = BasicInformation.id
        public static let id: EventID = 0x00
        public static let priority = EventPriority.critical
        public var softwareVersion: UInt32

        public init(softwareVersion: UInt32) { self.softwareVersion = softwareVersion }
        public var tlv: TLVValue { .fields([0: softwareVersion.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { softwareVersion = try tlv.field(0).unsigned() }
    }

    /// The node is about to stop.
    public struct ShutDown: ClusterEvent {
        public static let cluster = BasicInformation.id
        public static let id: EventID = 0x01
        public static let priority = EventPriority.critical

        public init() {}
        public var tlv: TLVValue { .structure([]) }
        public init(tlv: TLVValue) {}
    }

    /// The node leaves a fabric.
    public struct Leave: ClusterEvent {
        public static let cluster = BasicInformation.id
        public static let id: EventID = 0x02
        public static let priority = EventPriority.info
        public var fabric: FabricIndex

        public init(fabric: FabricIndex) { self.fabric = fabric }
        public var tlv: TLVValue { .fields([0: fabric.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) { fabric = try FabricIndex(tlv: tlv.field(0)) }
    }
}
