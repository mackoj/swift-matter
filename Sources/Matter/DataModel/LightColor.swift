/// The color of a light, in one of the forms Matter has for it. The brightness is apart, in ``LevelControl``.
@nonexhaustive
public enum LightColor: Hashable, Sendable {
    /// Each from 0 to 254. A hue of 0 is red, a third of the way is green, two thirds are blue, and it is red again. A
    /// saturation of 0 is white.
    case hue(UInt8, saturation: UInt8)
    /// A point of the CIE 1931 diagram, in 65536ths, up to 0xfeff.
    case xy(x: UInt16, y: UInt16)
    /// A white: a million divided by kelvins. More is warmer.
    case temperature(mireds: UInt16)

    var mode: ColorControl.Mode {
        switch self {
        case .hue: .hueAndSaturation
        case .xy: .xy
        case .temperature: .temperature
        }
    }

    /// The nearest color in another form.
    ///
    /// A light needs it when a command uses another form than the one before: the change starts from there. How is up to
    /// the device. This is for a light whose primaries are those of sRGB.
    func converted(to mode: ColorControl.Mode) -> LightColor {
        guard mode != self.mode else { return self }
        let point = self.point
        switch mode {
        case .hueAndSaturation, .enhancedHueAndSaturation: return Self.hue(at: point)
        case .xy: return .xy(x: Self.units(point.x * 65536, most: 0xfeff), y: Self.units(point.y * 65536, most: 0xfeff))
        case .temperature: return Self.temperature(at: point)
        }
    }

    /// Never traps, even on a value that is not a number.
    private static func units<Integer: FixedWidthInteger>(_ value: Double, most: Integer) -> Integer {
        value > 0 ? Integer(min(value.rounded(), Double(most))) : 0
    }

    private var point: (x: Double, y: Double) {
        switch self {
        case .xy(let x, let y): return (Double(x) / 65536, Double(y) / 65536)
        case .temperature(let mireds):
            // The color of a hot body: the cubic splines of Kim et al., good from 1667 K to 25000 K.
            let t = min(max(Double(mireds) / 1000, 0.04), 0.6)
            let x =
                t > 0.25
                ? ((-0.2661239 * t - 0.2343589) * t + 0.8776956) * t + 0.179910
                : ((-3.0258469 * t + 2.1070379) * t + 0.2226347) * t + 0.240390
            let y =
                if t > 1 / 2.222 {
                    ((-1.1063814 * x - 1.34811020) * x + 2.18555832) * x - 0.20219683
                } else if t > 0.25 {
                    ((-0.9549476 * x - 1.37418593) * x + 2.09137015) * x - 0.16748867
                } else {
                    ((3.0817580 * x - 5.87338670) * x + 3.75112997) * x - 0.37001483
                }
            return (x, y)
        case .hue(let hue, let saturation):
            let sector = Double(hue) / 254 * 6
            let white = 1 - Double(saturation) / 254
            // How much of a primary there is, by its distance on the circle of six sectors.
            func primary(at place: Double) -> Double {
                let distance = abs(sector - place)
                return white + (1 - white) * min(max(2 - min(distance, 6 - distance), 0), 1)
            }
            let (red, green, blue) = (primary(at: 0), primary(at: 2), primary(at: 4))
            let x = 0.4124 * red + 0.3576 * green + 0.1805 * blue
            let y = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            let z = 0.0193 * red + 0.1192 * green + 0.9505 * blue
            return (x / (x + y + z), y / (x + y + z))
        }
    }

    private static func hue(at point: (x: Double, y: Double)) -> LightColor {
        let (x, y, z) = (point.x, point.y, 1 - point.x - point.y)
        // A color out of the reach of the primaries has a negative one.
        let red = max(3.2406 * x - 1.5372 * y - 0.4986 * z, 0)
        let green = max(-0.9689 * x + 1.8758 * y + 0.0415 * z, 0)
        let blue = max(0.0557 * x - 0.2040 * y + 1.0570 * z, 0)
        let most = max(red, green, blue)
        let range = most - min(red, green, blue)
        guard range > 0 else { return .hue(0, saturation: 0) }
        var sector =
            switch most {
            case red: (green - blue) / range
            case green: 2 + (blue - red) / range
            default: 4 + (red - green) / range
            }
        if sector < 0 { sector += 6 }
        return .hue(units(sector / 6 * 254, most: 254), saturation: units(range / most * 254, most: 254))
    }

    /// McCamy's formula, for a white. Another color gets the nearest limit of the light, or something in between.
    private static func temperature(at point: (x: Double, y: Double)) -> LightColor {
        let n = (point.x - 0.3320) / (0.1858 - point.y)
        let kelvins = ((449 * n + 3525) * n + 6823.3) * n + 5520.33
        return .temperature(mireds: max(units(1_000_000 / kelvins, most: 0xfeff), 1))
    }
}
