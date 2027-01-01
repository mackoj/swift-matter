/// A numeric identifier that can't be mistaken for another kind.
public protocol MatterIdentifier: RawRepresentable, Hashable, Sendable, Comparable, ExpressibleByIntegerLiteral,
    CustomStringConvertible
where RawValue: FixedWidthInteger & UnsignedInteger & Sendable, IntegerLiteralType == RawValue {
    init(rawValue: RawValue)
}

extension MatterIdentifier {
    public init(integerLiteral value: RawValue) { self.init(rawValue: value) }
    public var description: String { "0x" + String(rawValue, radix: 16, uppercase: true) }
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var tlv: TLVValue { .uint(UInt64(rawValue)) }

    init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}

/// A node on a fabric. Operational node identifiers go from 1 to `0xFFFF_FFEF_FFFF_FFFF`.
public struct NodeID: MatterIdentifier {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public init(integerLiteral value: UInt64) { rawValue = value }

    public var isOperational: Bool { (1...0xffff_ffef_ffff_ffff).contains(rawValue) }

    /// A random operational identifier.
    public static func random() -> NodeID { NodeID(rawValue: .random(in: 1...0xffff_ffef_ffff_ffff)) }

    /// The subject that stands for a CASE Authenticated Tag in an access control entry.
    public init(authenticatedTag: UInt32) { rawValue = 0xffff_fffd_0000_0000 | UInt64(authenticatedTag) }

    var authenticatedTag: UInt32? {
        rawValue >> 32 == 0xffff_fffd ? UInt32(truncatingIfNeeded: rawValue) : nil
    }
}

/// Names a fabric, together with its root certificate.
public struct FabricID: MatterIdentifier {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
}

/// The number a device gives a fabric it belongs to, from 1 to 254.
public struct FabricIndex: MatterIdentifier {
    public var rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
}

/// A group of endpoints, which one message reaches together. Zero is no group.
public struct GroupID: MatterIdentifier {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
}

/// A company, in the list of the Connectivity Standards Alliance.
public struct VendorID: MatterIdentifier {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The first of the four identifiers reserved for tests and development.
    public static let test: VendorID = 0xfff1
}

/// A product, among those of its vendor.
public struct ProductID: MatterIdentifier {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
}

/// One function of a node, such as one of two plugs.
public struct EndpointID: MatterIdentifier {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// Endpoint 0, which describes the node itself.
    public static let root: EndpointID = 0
}

/// A kind of cluster: what an endpoint can do, such as being turned on and off.
public struct ClusterID: MatterIdentifier {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// Whether the number is a standard cluster's or a manufacturer's (section 7.19.2).
    var isValid: Bool {
        switch rawValue >> 16 {
        case 0: rawValue <= 0x7fff
        case ...0xfff4: (0xfc00...0xfffe).contains(rawValue & 0xffff)
        default: false
        }
    }
}

/// An attribute, among those of its cluster.
public struct AttributeID: MatterIdentifier {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let generatedCommandList: AttributeID = 0xfff8
    public static let acceptedCommandList: AttributeID = 0xfff9
    public static let attributeList: AttributeID = 0xfffb
    public static let featureMap: AttributeID = 0xfffc
    public static let clusterRevision: AttributeID = 0xfffd
}

/// A command, among those of its cluster.
public struct CommandID: MatterIdentifier {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

/// An event, among those of its cluster.
public struct EventID: MatterIdentifier {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

/// A kind of device, such as a dimmable light.
public struct DeviceTypeID: MatterIdentifier {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    var isValid: Bool { rawValue >> 16 <= 0xfff4 && rawValue & 0xffff <= 0xbfff }
}
