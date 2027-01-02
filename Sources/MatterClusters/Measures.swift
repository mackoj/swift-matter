// The numbers of these clusters that have a unit. Each keeps the raw value, so that nothing is lost on the way.
public import Matter

/// A length of time in whole seconds, such as what is left of a wash: `.seconds(90)`.
public struct ElapsedSeconds: TLVConvertible, Comparable {
    /// Seconds.
    public var rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The nearest time the protocol can tell, which is never beyond 136 years.
    public init(_ duration: Duration) { rawValue = .nearest(to: duration / .seconds(1)) }

    public static let zero = ElapsedSeconds(rawValue: 0)
    /// From 0 to 136 years.
    public static func seconds(_ seconds: UInt32) -> Self { Self(rawValue: seconds) }

    public var duration: Duration { .seconds(Int64(rawValue)) }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// A pressure, to a tenth of a kilopascal, which is a hectopascal.
public struct Pressure: TLVConvertible, Comparable {
    /// Tenths of a kilopascal.
    public var rawValue: Int16

    public init(rawValue: Int16) { self.rawValue = rawValue }

    /// The nearest pressure the protocol can tell, which is never beyond ±3 276 kPa. Check that a sensor's reading is a
    /// number first, and say `nil` when it isn't.
    public static func kilopascals(_ kilopascals: Double) -> Self { Self(rawValue: .nearest(to: kilopascals * 10)) }

    public var kilopascals: Double { Double(rawValue) / 10 }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.signed() }
}

/// A flow of water, to a tenth of a cubic metre per hour.
public struct Flow: TLVConvertible, Comparable {
    /// Tenths of a cubic metre per hour.
    public var rawValue: UInt16

    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The nearest flow the protocol can tell, which is never beyond 6 553 m³/h. Check that a sensor's reading is a number
    /// first, and say `nil` when it isn't.
    public static func cubicMetersPerHour(_ flow: Double) -> Self { Self(rawValue: .nearest(to: flow * 10)) }

    public var cubicMetersPerHour: Double { Double(rawValue) / 10 }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}

/// How much light falls on a surface. The protocol counts as the eye does, so that it is as precise by night as by day.
public struct Illuminance: TLVConvertible, Comparable {
    /// 10 000 × log₁₀(lux) + 1 (application cluster specification, section 2.2), and 0 for less than what can be measured.
    public var rawValue: UInt16

    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The nearest illuminance the protocol can tell, from 1 to 3.6 million lux, and 0 for less than one. Check that a
    /// sensor's reading is a number first, and say `nil` when it isn't.
    public static func lux(_ lux: Double) -> Self {
        guard lux >= 1 else { return Self(rawValue: 0) }
        // The last one that isn't above, then the nearer of it and the next.
        var (low, high) = (UInt16(1), UInt16(0xfffe))
        while low < high {
            let middle = high - (high - low) / 2
            if Self(rawValue: middle).lux <= lux { low = middle } else { high = middle - 1 }
        }
        let (below, above) = (Self(rawValue: low), Self(rawValue: min(low + 1, 0xfffe)))
        return lux - below.lux <= above.lux - lux ? below : above
    }

    /// Zero for less than what can be measured.
    public var lux: Double {
        guard rawValue > 0 else { return 0 }
        // 10 to the power of the exponent, a bit at a time: each square root stands for half of the bit before.
        var (rest, bit, root, result) = (Double(rawValue - 1) / 10_000, 8.0, 100_000_000.0, 1.0)
        while bit > 1e-16 {
            if rest >= bit {
                rest -= bit
                result *= root
            }
            bit /= 2
            root = root.squareRoot()
        }
        return result
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.unsigned() }
}
