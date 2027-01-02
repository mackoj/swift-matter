public import Matter

// Words for what the protocol numbers, in English and as the specification has them: to show a device that an app has no
// type for, or to write in a log. `nil` is for what is newer than Matter 1.6.1, and for what a manufacturer numbered.
// What is provisional in Matter, such as the humidistat, may have other numbers in a later version.

extension ClusterID {
    /// Such as `On/Off`.
    public var name: String? { Names.name(of: self) }
    /// Its revision in Matter 1.6.1. A device tells its own: ``Matter/Cluster/clusterRevision``.
    public var revision: UInt16? { Names.revision(of: self) }
}

extension AttributeID {
    /// Such as `Measured Value`. The same number is something else in another cluster.
    public func name(in cluster: ClusterID) -> String? {
        switch rawValue {
        case 0xfff8: "Generated Command List"
        case 0xfff9: "Accepted Command List"
        case 0xfffb: "Attribute List"
        case 0xfffc: "Feature Map"
        case 0xfffd: "Cluster Revision"
        default: Names.name(of: self, in: cluster)
        }
    }
}

extension CommandID {
    /// Such as `Move To Level`, for a command that a controller sends. An answer may have the number of another command.
    public func name(in cluster: ClusterID) -> String? { Names.name(of: self, in: cluster) }
}

extension EventID {
    /// Such as `Start Up`.
    public func name(in cluster: ClusterID) -> String? { Names.name(of: self, in: cluster) }
}

extension DeviceTypeID {
    /// Such as `Dimmable Light`.
    public var name: String? { Names.name(of: self) }
    /// Its revision in Matter 1.6.1. A device tells its own: ``Matter/Descriptor/DeviceType/revision``.
    public var revision: UInt16? { Names.revision(of: self) }
}

extension Descriptor.Tag {
    /// Such as `Left` or `Kitchen`. For a tag of a manufacturer, only its ``Matter/Descriptor/Tag/label`` tells.
    public var name: String? { manufacturer == nil ? Names.tag(tag, in: namespace) : nil }
}
