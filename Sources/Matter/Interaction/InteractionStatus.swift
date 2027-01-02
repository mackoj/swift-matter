/// The outcome of an interaction (section 8.10).
public struct InteractionStatus: RawRepresentable, Error, Hashable, Sendable, CustomStringConvertible {
    public var rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let success = Self(rawValue: 0x00)
    public static let failure = Self(rawValue: 0x01)
    public static let invalidSubscription = Self(rawValue: 0x7d)
    public static let unsupportedAccess = Self(rawValue: 0x7e)
    public static let unsupportedEndpoint = Self(rawValue: 0x7f)
    public static let invalidAction = Self(rawValue: 0x80)
    public static let unsupportedCommand = Self(rawValue: 0x81)
    public static let invalidCommand = Self(rawValue: 0x85)
    public static let unsupportedAttribute = Self(rawValue: 0x86)
    public static let constraintError = Self(rawValue: 0x87)
    public static let unsupportedWrite = Self(rawValue: 0x88)
    public static let resourceExhausted = Self(rawValue: 0x89)
    public static let notFound = Self(rawValue: 0x8b)
    public static let invalidDataType = Self(rawValue: 0x8d)
    public static let dataVersionMismatch = Self(rawValue: 0x92)
    public static let timeout = Self(rawValue: 0x94)
    public static let busy = Self(rawValue: 0x9c)
    public static let unsupportedCluster = Self(rawValue: 0xc3)
    public static let unsupportedEvent = Self(rawValue: 0xc7)
    public static let needsTimedInteraction = Self(rawValue: 0xc6)
    public static let timedRequestMismatch = Self(rawValue: 0xc9)
    public static let failsafeRequired = Self(rawValue: 0xca)
    public static let invalidInState = Self(rawValue: 0xcb)

    public var description: String { "status 0x" + rawValue.paddedHex }
}

extension InteractionStatus: TLVConvertible {
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { self.init(rawValue: try tlv.unsigned()) }
}
