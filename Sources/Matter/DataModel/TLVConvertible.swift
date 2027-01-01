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

/// An attribute of a cluster and the type of its value.
public struct Attribute<Value: TLVConvertible>: Hashable, Sendable {
    public var cluster: ClusterID
    public var id: AttributeID

    public init(_ cluster: ClusterID, _ id: AttributeID) {
        self.cluster = cluster
        self.id = id
    }
}

/// A command of a cluster, with its fields.
public protocol ClusterCommand: TLVConvertible {
    associatedtype Response: TLVConvertible
    static var cluster: ClusterID { get }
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
    static var cluster: ClusterID { get }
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
