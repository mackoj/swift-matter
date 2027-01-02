// The numbers of the protocol that have a unit. Each keeps the raw value, so that nothing is lost on the way.

/// A temperature, to a hundredth of a degree Celsius.
public struct Temperature: TLVConvertible, Comparable {
    /// Hundredths of a degree Celsius.
    public var rawValue: Int16

    public init(rawValue: Int16) { self.rawValue = rawValue }

    /// The nearest temperature the protocol can tell, which is never beyond ±327 °C. Check that a sensor's reading is a
    /// number first, and say `nil` when it isn't.
    public static func celsius(_ degrees: Double) -> Temperature { Temperature(rawValue: .nearest(to: degrees * 100)) }

    public var celsius: Double { Double(rawValue) / 100 }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.signed() }
}

/// A proportion, to a hundredth of a percent, such as a relative humidity.
public struct Percentage: TLVConvertible, Comparable {
    /// Hundredths of a percent.
    public var rawValue: UInt16

    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The nearest proportion the protocol can tell, from 0 to 655 %. Check that a sensor's reading is a number first,
    /// and say `nil` when it isn't.
    public static func percent(_ percents: Double) -> Percentage { Percentage(rawValue: .nearest(to: percents * 100)) }

    public var percent: Double { Double(rawValue) / 100 }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// A time to a tenth of a second, such as that of a fade: `.seconds(1.5)`.
public struct TenthsOfSecond: TLVConvertible, Comparable {
    /// Tenths of a second. 65 535 has a meaning of its own in some fields, and no duration gives it.
    public var rawValue: UInt16

    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The nearest time the protocol can tell, which is never beyond 109 minutes.
    public init(_ duration: Duration) { rawValue = min(.nearest(to: duration / .milliseconds(100)), 0xfffe) }

    public static let zero = TenthsOfSecond(rawValue: 0)
    /// The nearest time the protocol can tell, which is never beyond 109 minutes.
    public static func seconds(_ seconds: Double) -> Self { Self(rawValue: min(.nearest(to: seconds * 10), 0xfffe)) }

    public var duration: Duration { .milliseconds(100 * Int(rawValue)) }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// A time in whole seconds, such as that during which a device shows itself: `.seconds(15)`.
public struct WholeSeconds: TLVConvertible, Comparable {
    /// Seconds.
    public var rawValue: UInt16

    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The nearest time the protocol can tell, which is never beyond 18 hours.
    public init(_ duration: Duration) { rawValue = .nearest(to: duration / .seconds(1)) }

    public static let zero = WholeSeconds(rawValue: 0)
    /// From 0 to 18 hours.
    public static func seconds(_ seconds: UInt16) -> Self { Self(rawValue: seconds) }

    public var duration: Duration { .seconds(Int(rawValue)) }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// A date of a certificate or of an event.
///
/// With Foundation, `Date(timeIntervalSince1970: date.since1970 / .seconds(1))` makes one of it.
public struct MatterDate: Hashable, Sendable, Comparable {
    /// The time since 1970-01-01T00:00:00Z.
    public var since1970: Duration

    public init(since1970: Duration) { self.since1970 = since1970 }

    /// - Parameter seconds: since 2000-01-01T00:00:00Z, as certificates count.
    init(epochSeconds seconds: UInt32) { since1970 = .epoch2000 + .seconds(Int64(seconds)) }

    public static func < (a: Self, b: Self) -> Bool { a.since1970 < b.since1970 }
}

/// A date to a second, as the protocol sends it: ``MatterDate`` is for the app.
public struct EpochSeconds: TLVConvertible, Comparable {
    /// Seconds since 2000-01-01T00:00:00Z.
    public var rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The nearest date the protocol can tell, from 2000 to 2136.
    public init(_ date: MatterDate) { rawValue = .nearest(to: (date.since1970 - .epoch2000) / .seconds(1)) }

    public var date: MatterDate { MatterDate(since1970: .epoch2000 + .seconds(Int64(rawValue))) }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// A date to a microsecond, as the protocol sends it: ``MatterDate`` is for the app.
public struct EpochMicroseconds: TLVConvertible, Comparable {
    /// Microseconds since 2000-01-01T00:00:00Z.
    public var rawValue: UInt64

    public init(rawValue: UInt64) { self.rawValue = rawValue }

    /// The nearest date the protocol can tell, never before 2000.
    public init(_ date: MatterDate) {
        let (seconds, attoseconds) = (date.since1970 - .epoch2000).components
        rawValue = UInt64(clamping: seconds).multipliedClamping(by: 1_000_000)
        if seconds >= 0, rawValue < .max { rawValue += UInt64(clamping: attoseconds / 1_000_000_000_000) }
    }

    public var date: MatterDate {
        let (seconds, microseconds) = rawValue.quotientAndRemainder(dividingBy: 1_000_000)
        return MatterDate(since1970: .epoch2000 + .seconds(Int64(seconds)) + .microseconds(Int64(microseconds)))
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

extension UInt64 {
    fileprivate func multipliedClamping(by factor: UInt64) -> UInt64 {
        let (product, overflow) = multipliedReportingOverflow(by: factor)
        return overflow ? .max - factor : product
    }
}

extension FixedWidthInteger {
    /// The nearest integer, at the limits of the type if need be. What is not a number gives the lowest.
    package static func nearest(to value: Double) -> Self {
        guard value > Double(Self.min) else { return .min }
        return value < Double(Self.max) ? Self(value.rounded()) : .max
    }
}

extension Duration {
    /// From 1970 to 2000, where the protocol counts from.
    static let epoch2000 = Duration.seconds(946_684_800)

    /// Saturates: a negative duration gives 0.
    var wholeMilliseconds: UInt32 { .nearest(to: self / .milliseconds(1)) }
}
