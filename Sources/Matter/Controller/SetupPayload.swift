/// What a device's QR code or manual pairing code says (section 5.1).
public struct SetupPayload: Hashable, Sendable {
    /// The ways to reach a device that is not on the network yet.
    public struct Rendezvous: OptionSet, Hashable, Sendable {
        public var rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let softAccessPoint = Rendezvous(rawValue: 1)
        public static let bluetooth = Rendezvous(rawValue: 2)
        public static let onNetwork = Rendezvous(rawValue: 4)
    }

    /// What the user has to do before the device can be added.
    public enum Flow: UInt8, Hashable, Sendable {
        /// Nothing: it waits as soon as it is powered.
        case standard = 0
        /// Something on the device, such as a press on a button.
        case userAction = 1
        /// What the manufacturer's instructions say.
        case custom = 2
    }

    public var passcode: Passcode
    /// `nil` when the code was made of digits: they have room for a part of it only.
    public var discriminator: Discriminator? { didSet { if let discriminator { short = discriminator.short } } }
    /// The 4 upper bits, which are always known.
    private var short: UInt8
    /// Zero, when the code does not say.
    public var vendorID: VendorID
    /// Zero, when the code does not say.
    public var productID: ProductID
    /// Empty for a manual code, which does not say.
    public var rendezvous: Rendezvous
    public var flow: Flow

    /// What to print on a device.
    public init(
        passcode: Passcode, discriminator: Discriminator, vendorID: VendorID = 0, productID: ProductID = 0,
        rendezvous: Rendezvous = .onNetwork, flow: Flow = .standard
    ) {
        self.passcode = passcode
        self.discriminator = discriminator
        short = discriminator.short
        self.vendorID = vendorID
        self.productID = productID
        self.rendezvous = rendezvous
        self.flow = flow
    }

    /// Whether a device that waits to be added can be the one of this code. Several can be.
    public func matches(_ node: CommissionableNode) -> Bool {
        (discriminator.map { $0 == node.discriminator } ?? (short == node.discriminator.short))
            && (vendorID == 0 || node.vendorID == nil || node.vendorID == vendorID)
            && (productID == 0 || node.productID == nil || node.productID == productID)
    }

    /// Reads a QR code's text (`MT:…`) or a manual pairing code of 11 or 21 digits, with or without dashes.
    public init(code: String) throws(MatterError) {
        if code.hasPrefix("MT:") {
            guard let bytes = Self.base38Decode(code.dropFirst(3)), bytes.count >= 11 else { throw .invalidSetupCode }
            var bits = BitReader(bytes: bytes)
            guard bits.read(3) == 0 else { throw .invalidSetupCode }
            let vendor = VendorID(rawValue: UInt16(bits.read(16)))
            let product = ProductID(rawValue: UInt16(bits.read(16)))
            guard let flow = Flow(rawValue: UInt8(bits.read(2))) else { throw .invalidSetupCode }
            let rendezvous = Rendezvous(rawValue: UInt8(bits.read(8)))
            let discriminator = Discriminator(truncating: bits.read(12))
            self.init(
                passcode: try Passcode(bits.read(27)), discriminator: discriminator, vendorID: vendor,
                productID: product,
                rendezvous: rendezvous, flow: flow)
        } else {
            let digits = code.filter { $0 != "-" && $0 != " " }.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
            guard digits.count == 11 || digits.count == 21,
                digits.count == code.filter({ $0 != "-" && $0 != " " }).count,
                Self.checkDigit(digits.dropLast()) == digits.last
            else { throw .invalidSetupCode }
            func number(_ range: Range<Int>) -> UInt32 { digits[range].reduce(0) { $0 * 10 + UInt32($1) } }
            let (first, middle, last) = (number(0..<1), number(1..<6), number(6..<10))
            let isLong = first & 4 != 0
            guard first < 8, middle <= 0xffff, last <= 0x1fff, isLong == (digits.count == 21) else {
                throw .invalidSetupCode
            }
            var vendor: UInt32 = 0
            var product: UInt32 = 0
            if isLong {
                vendor = number(10..<15)
                product = number(15..<20)
                guard vendor <= 0xffff, product <= 0xffff else { throw .invalidSetupCode }
            }
            // The 4 upper bits of the discriminator, then 8 unknown ones.
            let short = UInt32(first & 3) << 2 | middle >> 14
            self.init(
                passcode: try Passcode(last << 14 | middle & 0x3fff),
                discriminator: Discriminator(truncating: short << 8),
                vendorID: VendorID(rawValue: UInt16(vendor)), productID: ProductID(rawValue: UInt16(product)),
                rendezvous: [], flow: isLong ? .custom : .standard)
            discriminator = nil
        }
    }

    /// The text to put in a QR code, or `nil` when this was read from digits, which hold less than a QR code.
    public var qrCode: String? {
        guard let discriminator else { return nil }
        var bits = BitWriter()
        bits.write(0, 3)
        bits.write(UInt32(vendorID.rawValue), 16)
        bits.write(UInt32(productID.rawValue), 16)
        bits.write(UInt32(flow.rawValue), 2)
        bits.write(UInt32(rendezvous.rawValue), 8)
        bits.write(UInt32(discriminator.rawValue), 12)
        bits.write(passcode.rawValue, 27)
        bits.write(0, 4)
        return "MT:" + Self.base38Encode(bits.bytes)
    }

    /// The manual pairing code: 11 digits, or 21 when the user needs instructions that depend on the product.
    public var manualCode: String {
        let short = UInt32(short)
        let passcode = passcode.rawValue
        func pad(_ value: UInt32, _ count: Int) -> String {
            let digits = String(value)
            return String(repeating: "0", count: count - digits.count) + digits
        }
        var text = pad(short >> 2 | (flow == .standard ? 0 : 4), 1)
        text += pad(passcode & 0x3fff | (short & 3) << 14, 5) + pad(passcode >> 14, 4)
        if flow != .standard { text += pad(UInt32(vendorID.rawValue), 5) + pad(UInt32(productID.rawValue), 5) }
        return text + String(Self.checkDigit(text.compactMap(\.wholeNumberValue)[...]))
    }

    // MARK: Verhoeff

    /// Verhoeff's check digit, computed in the dihedral group D5 rather than read from its tables.
    private static func checkDigit(_ digits: ArraySlice<Int>) -> Int {
        let permutation = [1, 5, 7, 6, 2, 8, 3, 0, 9, 4]
        func multiply(_ a: Int, _ b: Int) -> Int {
            switch (a < 5, b < 5) {
            case (true, true): (a + b) % 5
            case (true, false): (a + b) % 5 + 5
            case (false, true): (a - b) % 5 + 5
            case (false, false): (a - b + 5) % 5
            }
        }
        var check = 0
        for (position, digit) in digits.reversed().enumerated() {
            var value = digit
            for _ in 0..<(position + 1) % 8 { value = permutation[value] }
            check = multiply(check, value)
        }
        // The inverse: rotations negate, reflections are their own.
        return check < 5 ? (5 - check) % 5 : check
    }

    // MARK: Base 38

    private static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-.")

    private static func base38Encode(_ bytes: [UInt8]) -> String {
        var text = ""
        for start in stride(from: 0, to: bytes.count, by: 3) {
            let chunk = bytes[start..<min(start + 3, bytes.count)]
            var value = Int(UInt32(littleEndian: chunk))
            for _ in 0..<[0, 2, 4, 5][chunk.count] {
                text.append(alphabet[value % 38])
                value /= 38
            }
        }
        return text
    }

    private static func base38Decode(_ text: Substring) -> [UInt8]? {
        let digits = text.map { alphabet.firstIndex(of: $0) }
        var bytes: [UInt8] = []
        for start in stride(from: 0, to: digits.count, by: 5) {
            let chunk = digits[start..<min(start + 5, digits.count)]
            guard let count = [2: 1, 4: 2, 5: 3][chunk.count] else { return nil }
            var value = 0
            for digit in chunk.reversed() {
                guard let digit else { return nil }
                value = value * 38 + digit
            }
            guard value < 1 << (8 * count) else { return nil }
            bytes += UInt32(value).littleEndianBytes.prefix(count)
        }
        return bytes
    }

    /// Fields packed from the least significant bit of the first byte.
    private struct BitReader {
        let bytes: [UInt8]
        var position = 0

        mutating func read(_ count: Int) -> UInt32 {
            var value: UInt32 = 0
            for bit in 0..<count {
                value |= UInt32(bytes[position / 8] >> UInt8(position % 8) & 1) << UInt32(bit)
                position += 1
            }
            return value
        }
    }

    private struct BitWriter {
        var bytes: [UInt8] = []
        var position = 0

        mutating func write(_ value: UInt32, _ count: Int) {
            for bit in 0..<count {
                if position % 8 == 0 { bytes.append(0) }
                bytes[position / 8] |= UInt8(value >> UInt32(bit) & 1) << UInt8(position % 8)
                position += 1
            }
        }
    }
}
