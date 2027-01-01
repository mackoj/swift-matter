/// A Swift value with a TLV form: an attribute's value, or the fields of a command.
public protocol TLVConvertible: Hashable, Sendable {
    var tlv: TLVValue { get }
    init(tlv: TLVValue) throws(TLVError)
}

extension TLVValue: TLVConvertible {
    public var tlv: TLVValue { self }
    public init(tlv: TLVValue) { self = tlv }
}

extension Bool: TLVConvertible {
    public var tlv: TLVValue { .bool(self) }
    public init(tlv: TLVValue) throws(TLVError) { self = try tlv.boolean() }
}

extension String: TLVConvertible {
    public var tlv: TLVValue { .string(self) }
    public init(tlv: TLVValue) throws(TLVError) { self = try tlv.text() }
}

extension TLVConvertible where Self: FixedWidthInteger & UnsignedInteger {
    public var tlv: TLVValue { .uint(UInt64(self)) }
    public init(tlv: TLVValue) throws(TLVError) { self = try tlv.unsigned() }
}

extension TLVConvertible where Self: FixedWidthInteger & SignedInteger {
    public var tlv: TLVValue { .int(Int64(self)) }
    public init(tlv: TLVValue) throws(TLVError) { self = try tlv.signed() }
}

extension UInt8: TLVConvertible {}
extension UInt16: TLVConvertible {}
extension UInt32: TLVConvertible {}
extension UInt64: TLVConvertible {}
extension Int8: TLVConvertible {}
extension Int16: TLVConvertible {}
extension Int32: TLVConvertible {}
extension Int64: TLVConvertible {}

extension Float: TLVConvertible {
    public var tlv: TLVValue { .float(self) }
    public init(tlv: TLVValue) throws(TLVError) {
        guard case .float(let value) = tlv else { throw .unexpectedValue }
        self = value
    }
}

extension Double: TLVConvertible {
    public var tlv: TLVValue { .double(self) }
    public init(tlv: TLVValue) throws(TLVError) {
        guard case .double(let value) = tlv else { throw .unexpectedValue }
        self = value
    }
}

extension VendorID: TLVConvertible {}
extension ProductID: TLVConvertible {}
extension EndpointID: TLVConvertible {}
extension ClusterID: TLVConvertible {}
extension AttributeID: TLVConvertible {}
extension CommandID: TLVConvertible {}
extension EventID: TLVConvertible {}
extension DeviceTypeID: TLVConvertible {}
extension NodeID: TLVConvertible {}
extension FabricID: TLVConvertible {}
extension FabricIndex: TLVConvertible {}
extension GroupID: TLVConvertible {}

extension MatterIdentifier where Self: TLVConvertible {
    public var tlv: TLVValue { .uint(UInt64(rawValue)) }
    public init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}

/// An octet string. `[UInt8]` is a list of numbers.
public struct OctetString: TLVConvertible {
    public var bytes: [UInt8]
    public init(_ bytes: [UInt8]) { self.bytes = bytes }
    public var tlv: TLVValue { .bytes(bytes) }
    public init(tlv: TLVValue) throws(TLVError) { bytes = try tlv.octets() }
}

/// `nil` is TLV's null.
extension Optional: TLVConvertible where Wrapped: TLVConvertible {
    public var tlv: TLVValue { self?.tlv ?? .null }
    public init(tlv: TLVValue) throws(TLVError) { self = tlv == .null ? nil : try Wrapped(tlv: tlv) }
}

extension Array: TLVConvertible where Element: TLVConvertible {
    public var tlv: TLVValue { .array(map(\.tlv)) }
    public init(tlv: TLVValue) throws(TLVError) {
        guard case .array(let values) = tlv else { throw .unexpectedValue }
        self = []
        for value in values { append(try Element(tlv: value)) }
    }
}

/// A kind of cluster: what an endpoint can do, such as being turned on and off.
///
/// The library has an enumeration without cases for each one, such as ``OnOff``. Yours are made the same way:
///
/// ```swift
/// enum Fan: Cluster {
///     static let id: ClusterID = 0xfff1_fc00
///     static let speed = Attribute<UInt8>(0x0000)
/// }
/// ```
public protocol Cluster: Sendable {
    /// The options a device chooses from. A cluster that has none leaves this out.
    associatedtype Features: ClusterFeatures = NoFeatures
    static var id: ClusterID { get }
}

extension Cluster {
    /// One of the cluster's attributes, as in `static let speed = Attribute<UInt8>(0x0000)`.
    public typealias Attribute<Value: TLVConvertible> = Matter.Attribute<Self, Value>

    /// The features that a device has chosen.
    public static var featureMap: Attribute<Features> { Attribute(.featureMap) }
    /// The revision of the cluster's definition that a device follows.
    public static var clusterRevision: Attribute<UInt16> { Attribute(.clusterRevision) }
}

/// The features of a cluster, each with its bit:
///
/// ```swift
/// struct Features: ClusterFeatures {
///     let rawValue: UInt32
///     static let multiSpeed = Self(rawValue: 1 << 0)
/// }
/// ```
public protocol ClusterFeatures: OptionSet, TLVConvertible where RawValue == UInt32, Element == Self {}

extension ClusterFeatures {
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}

/// The features of a cluster that has none.
public struct NoFeatures: ClusterFeatures {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

/// A choice among the values of a cluster. One that a newer device sends and this library has no name for is kept.
///
/// ```swift
/// struct Airflow: ClusterEnumeration {
///     let rawValue: UInt8
///     static let forward = Self(rawValue: 0)
///     static let reverse = Self(rawValue: 1)
/// }
/// ```
public protocol ClusterEnumeration: RawRepresentable, TLVConvertible
where RawValue: FixedWidthInteger & UnsignedInteger & Sendable {
    init(rawValue: RawValue)
}

extension ClusterEnumeration {
    public var tlv: TLVValue { .uint(UInt64(rawValue)) }
    public init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}

/// A set of a cluster's options, each with its bit. Those that this library has no name for are kept.
public protocol ClusterBitmap: OptionSet, TLVConvertible
where RawValue: FixedWidthInteger & UnsignedInteger & Sendable, Element == Self {}

extension ClusterBitmap {
    public var tlv: TLVValue { .uint(UInt64(rawValue)) }
    public init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}

/// An attribute of a cluster and the type of its value.
///
/// It is declared in its ``Cluster``, which gives the name `Attribute` its first parameter.
public struct Attribute<Owner: Cluster, Value: TLVConvertible>: Hashable, Sendable {
    public var id: AttributeID
    public var cluster: ClusterID { Owner.id }

    public init(_ id: AttributeID) { self.id = id }
}

/// A command of a cluster, with its fields.
public protocol ClusterCommand: TLVConvertible {
    /// The cluster it belongs to.
    associatedtype Cluster: Matter.Cluster
    associatedtype Response: TLVConvertible
    static var id: CommandID { get }
    /// The identifier of ``Response``, or `nil` when the answer is a mere status.
    static var responseID: CommandID? { get }
    /// The command must be announced first, so that a recorded one can't be replayed late.
    static var isTimed: Bool { get }
}

extension ClusterCommand {
    public static var isTimed: Bool { false }
}

extension ClusterCommand where Response == NoFields {
    public static var responseID: CommandID? { nil }
}

/// An event of a cluster, with its fields.
public protocol ClusterEvent: TLVConvertible {
    /// The cluster it belongs to.
    associatedtype Cluster: Matter.Cluster
    static var id: EventID { get }
    static var priority: EventPriority { get }
}

/// The fields of a command that has none, and the response of one that only reports success.
public struct NoFields: TLVConvertible {
    public init() {}
    public var tlv: TLVValue { .structure([]) }
    public init(tlv: TLVValue) {}
}

/// A command without fields.
public protocol FieldlessCommand: ClusterCommand where Response == NoFields {
    init()
}

extension FieldlessCommand {
    public var tlv: TLVValue { .structure([]) }
    public init(tlv: TLVValue) { self.init() }
}
