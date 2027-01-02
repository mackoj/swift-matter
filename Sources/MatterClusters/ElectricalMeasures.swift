// The units of electricity. The protocol counts in thousandths of each, signed in most clusters, and unsigned in
// ``PowerSource``: the SDK refuses one for the other.
public import Matter

/// A measure to a thousandth of its unit, such as a ``Voltage``: `.volts(230)`. It keeps the raw value, so that nothing is
/// lost on the way.
public struct Measure<Unit, RawValue: FixedWidthInteger & TLVConvertible>: TLVConvertible, Comparable {
    /// Thousandths of the unit.
    public var rawValue: RawValue

    public init(rawValue: RawValue) { self.rawValue = rawValue }

    /// The nearest that the protocol can tell. Check that a sensor's reading is a number first, and say `nil` when it isn't.
    init(nearest value: Double) { rawValue = .nearest(to: value * 1_000) }
    var value: Double { Double(rawValue) / 1_000 }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try RawValue(tlv: tlv) }
}

/// The units that a ``Measure`` can have.
public enum ElectricalUnit {
    /// Of a voltage.
    public enum Volt {}
    /// Of a current.
    public enum Ampere {}
    /// Of what a battery holds.
    public enum AmpereHour {}
    /// Of a frequency.
    public enum Hertz {}
    /// Of a power that does some work.
    public enum Watt {}
    /// Of what goes back and forth without doing any work.
    public enum VoltAmpereReactive {}
    /// Of the volts times the amperes, whether they do any work or not.
    public enum VoltAmpere {}
    /// Of an energy.
    public enum WattHour {}
    /// Of a reactive power during a time.
    public enum VoltAmpereReactiveHour {}
    /// Of an apparent power during a time.
    public enum VoltAmpereHour {}
}

/// `.volts(230)`.
public typealias Voltage = Measure<ElectricalUnit.Volt, Int64>
/// `.amperes(16)`. Negative when it flows out of the device.
public typealias ElectricCurrent = Measure<ElectricalUnit.Ampere, Int64>
/// `.hertz(50)`.
public typealias Frequency = Measure<ElectricalUnit.Hertz, Int64>
/// `.watts(2_000)`. Negative when the device gives it.
public typealias Power = Measure<ElectricalUnit.Watt, Int64>
/// What goes back and forth without doing any work.
public typealias ReactivePower = Measure<ElectricalUnit.VoltAmpereReactive, Int64>
/// The volts times the amperes, whether they do any work or not.
public typealias ApparentPower = Measure<ElectricalUnit.VoltAmpere, Int64>
/// `.wattHours(500)` or `.kilowattHours(0.5)`.
public typealias Energy = Measure<ElectricalUnit.WattHour, Int64>
/// What went back and forth without doing any work.
public typealias ReactiveEnergy = Measure<ElectricalUnit.VoltAmpereReactiveHour, Int64>
/// An ``ApparentPower`` during a time.
public typealias ApparentEnergy = Measure<ElectricalUnit.VoltAmpereHour, Int64>

/// The voltage of a ``PowerSource``, which is never negative.
public typealias SupplyVoltage = Measure<ElectricalUnit.Volt, UInt32>
/// The current of a ``PowerSource``, which is never negative.
public typealias SupplyCurrent = Measure<ElectricalUnit.Ampere, UInt32>
/// What a battery holds: `.ampereHours(2.4)`.
public typealias BatteryCapacity = Measure<ElectricalUnit.AmpereHour, UInt32>

extension Measure where Unit == ElectricalUnit.Volt {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func volts(_ volts: Double) -> Self { Self(nearest: volts) }
    public var volts: Double { value }
}

extension Measure where Unit == ElectricalUnit.Ampere {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func amperes(_ amperes: Double) -> Self { Self(nearest: amperes) }
    public var amperes: Double { value }
}

extension Measure where Unit == ElectricalUnit.AmpereHour {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func ampereHours(_ ampereHours: Double) -> Self { Self(nearest: ampereHours) }
    public var ampereHours: Double { value }
}

extension Measure where Unit == ElectricalUnit.Hertz {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func hertz(_ hertz: Double) -> Self { Self(nearest: hertz) }
    public var hertz: Double { value }
}

extension Measure where Unit == ElectricalUnit.Watt {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func watts(_ watts: Double) -> Self { Self(nearest: watts) }
    public var watts: Double { value }
}

extension Measure where Unit == ElectricalUnit.VoltAmpereReactive {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func voltAmperesReactive(_ voltAmperes: Double) -> Self { Self(nearest: voltAmperes) }
    public var voltAmperesReactive: Double { value }
}

extension Measure where Unit == ElectricalUnit.VoltAmpere {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func voltAmperes(_ voltAmperes: Double) -> Self { Self(nearest: voltAmperes) }
    public var voltAmperes: Double { value }
}

extension Measure where Unit == ElectricalUnit.WattHour {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func wattHours(_ wattHours: Double) -> Self { Self(nearest: wattHours) }
    /// The nearest that the protocol can tell, to a thousandth of a watt-hour.
    public static func kilowattHours(_ kilowattHours: Double) -> Self { Self(nearest: kilowattHours * 1_000) }
    public var wattHours: Double { value }
    public var kilowattHours: Double { value / 1_000 }
}

extension Measure where Unit == ElectricalUnit.VoltAmpereReactiveHour {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func voltAmpereReactiveHours(_ hours: Double) -> Self { Self(nearest: hours) }
    public var voltAmpereReactiveHours: Double { value }
}

extension Measure where Unit == ElectricalUnit.VoltAmpereHour {
    /// The nearest that the protocol can tell, to a thousandth.
    public static func voltAmpereHours(_ hours: Double) -> Self { Self(nearest: hours) }
    public var voltAmpereHours: Double { value }
}

/// An amount of money. The currency is next to it, often in another attribute, and says where the decimal point is.
public struct Money: TLVConvertible, Comparable {
    /// The amount without its decimal point: 2 315 is 0.2315 in a currency given with four decimals.
    public var rawValue: Int64

    public init(rawValue: Int64) { self.rawValue = rawValue }

    /// The amount in units of the currency, such as euros.
    public func amount(in currency: CommodityPrice.Currency) -> Double {
        Double(rawValue) / (0..<currency.decimalPoints).reduce(1.0) { power, _ in power * 10 }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var tlv: TLVValue { rawValue.tlv }
    public init(tlv: TLVValue) throws(TLVError) { rawValue = try tlv.signed() }
}
