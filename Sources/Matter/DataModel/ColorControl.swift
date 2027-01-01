/// Color Control (application cluster specification, section 3.2).
public enum ColorControl: Cluster {
    public static let id: ClusterID = 0x0300

    /// What a device can have of this cluster.
    public struct Features: ClusterFeatures {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static let hueAndSaturation = Self(rawValue: 1 << 0)
        /// A hue of 16 bits.
        public static let enhancedHue = Self(rawValue: 1 << 1)
        /// The color can go round by itself.
        public static let colorLoop = Self(rawValue: 1 << 2)
        public static let xy = Self(rawValue: 1 << 3)
        public static let colorTemperature = Self(rawValue: 1 << 4)
    }

    /// From 0 to 254, all around the circle: 0 is red, a third is green and two thirds are blue.
    public static let currentHue = Attribute<UInt8>(0x0000)
    /// From 0 for white to 254.
    public static let currentSaturation = Attribute<UInt8>(0x0001)
    /// How long until the end of the change under way.
    public static let remainingTime = Attribute<TenthsOfSecond>(0x0002)
    /// CIE 1931, in 65536ths.
    public static let currentX = Attribute<UInt16>(0x0003)
    /// CIE 1931, in 65536ths.
    public static let currentY = Attribute<UInt16>(0x0004)
    /// The warmth of the white: a million divided by kelvins.
    public static let colorTemperatureMireds = Attribute<UInt16>(0x0007)
    /// Which attributes tell the color. The others may be out of date.
    public static let colorMode = Attribute<Mode>(0x0008)
    public static let options = Attribute<UInt8>(0x000f)
    public static let numberOfPrimaries = Attribute<UInt8?>(0x0010)
    /// The same as ``colorMode``, but for lights with the finer hue.
    public static let enhancedColorMode = Attribute<Mode>(0x4001)
    /// The same bits as the feature map: 0 for hue and saturation, 3 for x and y, 4 for color temperature.
    public static let colorCapabilities = Attribute<UInt16>(0x400a)
    /// The coldest white the light can make.
    public static let colorTempPhysicalMinMireds = Attribute<UInt16>(0x400b)
    /// The warmest white the light can make.
    public static let colorTempPhysicalMaxMireds = Attribute<UInt16>(0x400c)
    /// The white at full brightness, when the white follows the brightness.
    public static let coupleColorTempToLevelMinMireds = Attribute<UInt16>(0x400d)
    /// The white after a power cut, or `nil` for the same color as before.
    public static let startUpColorTemperatureMireds = Attribute<UInt16?>(0x4010)

    /// The form in which a light was last given its color.
    public enum Mode: UInt8, TLVConvertible {
        case hueAndSaturation = 0
        case xy = 1
        case temperature = 2
        /// A hue of 16 bits, which this library's own lights don't have.
        case enhancedHueAndSaturation = 3

        public var tlv: TLVValue { rawValue.tlv }
        public init(tlv: TLVValue) throws(TLVError) {
            guard let mode = Mode(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
            self = mode
        }
    }

    /// The way around the circle of hues.
    public enum HueDirection: UInt8, TLVConvertible {
        case shortest = 0
        case longest = 1
        case up = 2
        case down = 3

        public var tlv: TLVValue { rawValue.tlv }
        public init(tlv: TLVValue) throws(TLVError) {
            guard let direction = HueDirection(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
            self = direction
        }
    }

    /// Which way a color moves, until it is stopped.
    public enum Movement: UInt8, TLVConvertible {
        case stop = 0
        case up = 1
        case down = 3

        public var tlv: TLVValue { rawValue.tlv }
        public init(tlv: TLVValue) throws(TLVError) {
            guard let movement = Movement(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
            self = movement
        }
    }

    /// Which way a step goes.
    public enum Direction: UInt8, TLVConvertible {
        case up = 1
        case down = 3

        public var tlv: TLVValue { rawValue.tlv }
        public init(tlv: TLVValue) throws(TLVError) {
            guard let direction = Direction(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }
            self = direction
        }
    }

    /// A command's own fields, then the two that every command has to change ``options`` for itself.
    private static func fields(_ own: [TLVValue]) -> TLVValue {
        .structure(
            (own + [.uint(0), .uint(0)]).enumerated().map { TLVElement(tag: .context(UInt8($0)), value: $1) })
    }

    /// Changes the hue alone.
    public struct MoveToHue: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x00
        /// Up to 254.
        public var hue: UInt8
        public var direction: HueDirection
        public var transitionTime: TenthsOfSecond

        public init(hue: UInt8, direction: HueDirection = .shortest, transitionTime: TenthsOfSecond = .zero) {
            self.hue = hue
            self.direction = direction
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([hue.tlv, direction.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            hue = try tlv.field(0).unsigned()
            direction = try .init(tlv: tlv.field(1))
            transitionTime = try TenthsOfSecond(tlv: tlv.field(2))
        }
    }

    /// Changes the hue, round and round, until ``StopMoveStep``.
    public struct MoveHue: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x01
        public var movement: Movement
        /// Hues a second, from 1.
        public var rate: UInt8

        public init(_ movement: Movement, rate: UInt8 = 0) {
            self.movement = movement
            self.rate = rate
        }
        public var tlv: TLVValue { ColorControl.fields([movement.tlv, rate.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            movement = try .init(tlv: tlv.field(0))
            rate = try tlv.field(1).unsigned()
        }
    }

    /// Changes the hue by some amount, past the end of the circle if need be.
    public struct StepHue: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x02
        public var direction: Direction
        /// From 1.
        public var size: UInt8
        /// This command has no room for more than 25.5 seconds.
        public var transitionTime: TenthsOfSecond

        public init(_ direction: Direction, size: UInt8, transitionTime: TenthsOfSecond = .zero) {
            self.direction = direction
            self.size = size
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue {
            ColorControl.fields([direction.tlv, size.tlv, min(transitionTime.rawValue, 255).tlv])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            size = try tlv.field(1).unsigned()
            transitionTime = TenthsOfSecond(rawValue: UInt16(try tlv.field(2).unsigned(UInt8.self)))
        }
    }

    /// Changes the saturation alone.
    public struct MoveToSaturation: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x03
        /// Up to 254.
        public var saturation: UInt8
        public var transitionTime: TenthsOfSecond

        public init(saturation: UInt8, transitionTime: TenthsOfSecond = .zero) {
            self.saturation = saturation
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([saturation.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            saturation = try tlv.field(0).unsigned()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(1))
        }
    }

    /// Changes the saturation until it ends or ``StopMoveStep``.
    public struct MoveSaturation: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x04
        public var movement: Movement
        /// Saturations a second, from 1.
        public var rate: UInt8

        public init(_ movement: Movement, rate: UInt8 = 0) {
            self.movement = movement
            self.rate = rate
        }
        public var tlv: TLVValue { ColorControl.fields([movement.tlv, rate.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            movement = try .init(tlv: tlv.field(0))
            rate = try tlv.field(1).unsigned()
        }
    }

    /// Changes the saturation by some amount.
    public struct StepSaturation: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x05
        public var direction: Direction
        /// From 1.
        public var size: UInt8
        /// This command has no room for more than 25.5 seconds.
        public var transitionTime: TenthsOfSecond

        public init(_ direction: Direction, size: UInt8, transitionTime: TenthsOfSecond = .zero) {
            self.direction = direction
            self.size = size
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue {
            ColorControl.fields([direction.tlv, size.tlv, min(transitionTime.rawValue, 255).tlv])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            size = try tlv.field(1).unsigned()
            transitionTime = TenthsOfSecond(rawValue: UInt16(try tlv.field(2).unsigned(UInt8.self)))
        }
    }

    /// Changes the color, the hue by the shortest way.
    public struct MoveToHueAndSaturation: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x06
        /// Up to 254.
        public var hue: UInt8
        /// Up to 254.
        public var saturation: UInt8
        public var transitionTime: TenthsOfSecond

        public init(hue: UInt8, saturation: UInt8, transitionTime: TenthsOfSecond = .zero) {
            self.hue = hue
            self.saturation = saturation
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([hue.tlv, saturation.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            hue = try tlv.field(0).unsigned()
            saturation = try tlv.field(1).unsigned()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(2))
        }
    }

    /// Changes the color to a point of the CIE 1931 diagram.
    public struct MoveToColor: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x07
        /// In 65536ths, up to 0xfeff.
        public var x: UInt16
        /// In 65536ths, up to 0xfeff.
        public var y: UInt16
        public var transitionTime: TenthsOfSecond

        public init(x: UInt16, y: UInt16, transitionTime: TenthsOfSecond = .zero) {
            self.x = x
            self.y = y
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([x.tlv, y.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            x = try tlv.field(0).unsigned()
            y = try tlv.field(1).unsigned()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(2))
        }
    }

    /// Moves the color in the CIE 1931 diagram until its edges or ``StopMoveStep``. Two zeros stop it.
    public struct MoveColor: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x08
        /// 65536ths a second.
        public var rateX: Int16
        /// 65536ths a second.
        public var rateY: Int16

        public init(rateX: Int16, rateY: Int16) {
            self.rateX = rateX
            self.rateY = rateY
        }
        public var tlv: TLVValue { ColorControl.fields([rateX.tlv, rateY.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            rateX = try tlv.field(0).signed()
            rateY = try tlv.field(1).signed()
        }
    }

    /// Moves the color in the CIE 1931 diagram by some amount.
    public struct StepColor: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x09
        /// In 65536ths.
        public var x: Int16
        /// In 65536ths.
        public var y: Int16
        public var transitionTime: TenthsOfSecond

        public init(x: Int16, y: Int16, transitionTime: TenthsOfSecond = .zero) {
            self.x = x
            self.y = y
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([x.tlv, y.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            x = try tlv.field(0).signed()
            y = try tlv.field(1).signed()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(2))
        }
    }

    /// Makes the light white, as warm as asked, or as near as the light can.
    public struct MoveToColorTemperature: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x0a
        /// A million divided by kelvins, up to 0xfeff: more is warmer.
        public var mireds: UInt16
        public var transitionTime: TenthsOfSecond

        public init(mireds: UInt16, transitionTime: TenthsOfSecond = .zero) {
            self.mireds = mireds
            self.transitionTime = transitionTime
        }
        public var tlv: TLVValue { ColorControl.fields([mireds.tlv, transitionTime.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            mireds = try tlv.field(0).unsigned()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(1))
        }
    }

    /// Leaves the color as it is.
    public struct StopMoveStep: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x47

        public init() {}
        public var tlv: TLVValue { ColorControl.fields([]) }
        public init(tlv: TLVValue) {}
    }

    /// Makes the white warmer, which is up, or colder, until a limit or ``StopMoveStep``.
    public struct MoveColorTemperature: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x4b
        public var movement: Movement
        /// Mireds a second, from 1.
        public var rate: UInt16
        /// Mireds to stop at, or 0 for the light's own limit.
        public var minimum: UInt16
        /// Mireds to stop at, or 0 for the light's own limit.
        public var maximum: UInt16

        public init(_ movement: Movement, rate: UInt16 = 0, minimum: UInt16 = 0, maximum: UInt16 = 0) {
            self.movement = movement
            self.rate = rate
            self.minimum = minimum
            self.maximum = maximum
        }
        public var tlv: TLVValue { ColorControl.fields([movement.tlv, rate.tlv, minimum.tlv, maximum.tlv]) }
        public init(tlv: TLVValue) throws(TLVError) {
            movement = try .init(tlv: tlv.field(0))
            rate = try tlv.field(1).unsigned()
            minimum = try tlv.field(2).unsigned()
            maximum = try tlv.field(3).unsigned()
        }
    }

    /// Makes the white warmer, which is up, or colder, by some amount.
    public struct StepColorTemperature: ClusterCommand {
        public typealias Response = NoFields
        public typealias Cluster = ColorControl
        public static let id: CommandID = 0x4c
        public var direction: Direction
        /// In mireds, from 1.
        public var size: UInt16
        public var transitionTime: TenthsOfSecond
        /// Mireds to stop at, or 0 for the light's own limit.
        public var minimum: UInt16
        /// Mireds to stop at, or 0 for the light's own limit.
        public var maximum: UInt16

        public init(
            _ direction: Direction, size: UInt16, transitionTime: TenthsOfSecond = .zero, minimum: UInt16 = 0,
            maximum: UInt16 = 0
        ) {
            self.direction = direction
            self.size = size
            self.transitionTime = transitionTime
            self.minimum = minimum
            self.maximum = maximum
        }
        public var tlv: TLVValue {
            ColorControl.fields([direction.tlv, size.tlv, transitionTime.tlv, minimum.tlv, maximum.tlv])
        }
        public init(tlv: TLVValue) throws(TLVError) {
            direction = try .init(tlv: tlv.field(0))
            size = try tlv.field(1).unsigned()
            transitionTime = try TenthsOfSecond(tlv: tlv.field(2))
            minimum = try tlv.field(3).unsigned()
            maximum = try tlv.field(4).unsigned()
        }
    }
}
