/// The secret printed on a device, which whoever adds it must know: 8 digits, without the trivial ones
/// (section 5.1.7).
public struct Passcode: Hashable, Sendable {
    public let rawValue: UInt32

    /// Throws for a number that the specification forbids, such as 11111111 or 12345678.
    public init(_ rawValue: UInt32) throws(SetupCodeError) {
        guard (1...99_999_998).contains(rawValue), rawValue % 11_111_111 != 0, rawValue != 12_345_678,
            rawValue != 87_654_321
        else { throw .forbiddenPasscode }
        self.rawValue = rawValue
    }

    /// Draws one. Every unit of a product needs its own.
    public static func random() -> Passcode {
        while true {
            if let passcode = try? Passcode(.random(in: 1...99_999_998)) { return passcode }
        }
    }
}

/// A number from 0 to 4095 that tells apart the devices waiting to be added.
public struct Discriminator: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: UInt16

    /// Throws above 4095.
    public init(_ rawValue: UInt16) throws(SetupCodeError) {
        guard rawValue < 4096 else { throw .discriminatorTooLarge }
        self.rawValue = rawValue
    }

    /// - Parameter bits: only the 12 lower ones count.
    init(truncating bits: UInt32) { rawValue = UInt16(truncatingIfNeeded: bits) & 0xfff }

    /// Draws one.
    public static func random() -> Discriminator { Discriminator(truncating: .random(in: 0 ... .max)) }

    /// The 4 upper bits, all that a manual code has room for.
    var short: UInt8 { UInt8(rawValue >> 8) }

    public var description: String { "\(rawValue)" }
}
