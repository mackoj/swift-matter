/// The tag of a ``TLVElement`` (Matter Core specification, appendix A.2).
public enum TLVTag: Hashable, Sendable {
    case anonymous
    /// Names a field of the enclosing structure or list.
    case context(UInt8)
    /// A tag of the Matter protocol's own profile.
    case common(UInt32)
    /// A tag of a profile that the context implies.
    case implicit(UInt32)
    case fullyQualified(vendor: UInt16, profile: UInt16, tag: UInt32)
}

/// A value in Matter's Tag-Length-Value encoding.
///
/// Integers don't record the width they were sent with: encoding uses the smallest one, as the specification asks.
public enum TLVValue: Hashable, Sendable {
    case int(Int64)
    case uint(UInt64)
    case bool(Bool)
    case float(Float)
    case double(Double)
    case string(String)
    case bytes([UInt8])
    case null
    case structure([TLVElement])
    case array([TLVValue])
    /// An ordered collection whose members may be tagged or not, such as a path or a distinguished name.
    case list([TLVElement])
}

/// A value with its tag, in a structure or a list.
public struct TLVElement: Hashable, Sendable {
    public var tag: TLVTag
    public var value: TLVValue

    public init(tag: TLVTag, value: TLVValue) {
        self.tag = tag
        self.value = value
    }
}

/// Why bytes or a value can't be read.
@nonexhaustive
public enum TLVError: Error, Hashable, Sendable {
    case truncated
    /// A reserved element type, text that is not UTF-8, or a length no buffer can hold.
    case invalidElement
    /// Containers nested deeper than ``TLVValue/maximumDepth``.
    case tooDeep
    /// Bytes after the outermost element.
    case trailingBytes
    /// The value is well formed, but not what this field holds.
    case unexpectedValue
}

extension TLVValue {
    /// Deeper than any Matter message, and shallow enough that a hostile one can't exhaust the stack.
    public static let maximumDepth = 32

    /// A structure whose fields have context tags. A field whose value is `nil` is left out.
    public static func fields(_ fields: KeyValuePairs<UInt8, TLVValue?>) -> TLVValue {
        .structure(tagged(fields))
    }

    static func path(_ fields: KeyValuePairs<UInt8, TLVValue?>) -> TLVValue { .list(tagged(fields)) }

    private static func tagged(_ fields: KeyValuePairs<UInt8, TLVValue?>) -> [TLVElement] {
        fields.compactMap { tag, value in value.map { TLVElement(tag: .context(tag), value: $0) } }
    }

    /// The member of a structure or list with this context tag.
    public subscript(tag: UInt8) -> TLVValue? {
        switch self {
        case .structure(let members), .list(let members): members.first { $0.tag == .context(tag) }?.value
        default: nil
        }
    }

    // Accessors that throw, for decoding what a peer sent.

    /// The field, or ``TLVError/unexpectedValue`` when it is missing.
    public func field(_ tag: UInt8) throws(TLVError) -> TLVValue {
        guard let value = self[tag] else { throw .unexpectedValue }
        return value
    }

    /// The value as an unsigned integer that fits `type`.
    public func unsigned<T: FixedWidthInteger & UnsignedInteger>(_ type: T.Type = T.self) throws(TLVError) -> T {
        guard case .uint(let value) = self, let value = T(exactly: value) else { throw .unexpectedValue }
        return value
    }

    /// The value as a signed integer that fits `type`.
    public func signed<T: FixedWidthInteger & SignedInteger>(_ type: T.Type = T.self) throws(TLVError) -> T {
        guard case .int(let value) = self, let value = T(exactly: value) else { throw .unexpectedValue }
        return value
    }

    /// The Boolean it holds. Throws ``TLVError/unexpectedValue`` for any other value.
    public func boolean() throws(TLVError) -> Bool {
        guard case .bool(let value) = self else { throw .unexpectedValue }
        return value
    }

    /// The string it holds. Throws ``TLVError/unexpectedValue`` for any other value.
    public func text() throws(TLVError) -> String {
        guard case .string(let value) = self else { throw .unexpectedValue }
        return value
    }

    /// The bytes it holds. Throws ``TLVError/unexpectedValue`` for any other value.
    public func octets() throws(TLVError) -> [UInt8] {
        guard case .bytes(let value) = self else { throw .unexpectedValue }
        return value
    }

    func octets(count: Int) throws(TLVError) -> [UInt8] {
        let bytes = try octets()
        guard bytes.count == count else { throw .unexpectedValue }
        return bytes
    }

    /// The members of an array, or the values of a list.
    public func elements() throws(TLVError) -> [TLVValue] {
        switch self {
        case .array(let values): return values
        case .list(let members): return members.map(\.value)
        default: throw .unexpectedValue
        }
    }
}

// MARK: Encoding

extension TLVValue {
    /// The bytes of this value as an anonymous element, the form of a whole message.
    public func encoded() -> [UInt8] {
        var bytes: [UInt8] = []
        append(tag: .anonymous, to: &bytes)
        return bytes
    }

    private func append(tag: TLVTag, to bytes: inout [UInt8]) {
        func start(_ type: UInt8) {
            let (control, tagBytes): (UInt8, [UInt8]) =
                switch tag {
                case .anonymous: (0, [])
                case .context(let number): (1, [number])
                case .common(let number):
                    number <= 0xffff ? (2, UInt16(number).littleEndianBytes) : (3, number.littleEndianBytes)
                case .implicit(let number):
                    number <= 0xffff ? (4, UInt16(number).littleEndianBytes) : (5, number.littleEndianBytes)
                case .fullyQualified(let vendor, let profile, let number):
                    (
                        number <= 0xffff ? 6 : 7,
                        vendor.littleEndianBytes + profile.littleEndianBytes
                            + (number <= 0xffff ? UInt16(number).littleEndianBytes : number.littleEndianBytes)
                    )
                }
            bytes.append(control << 5 | type)
            bytes += tagBytes
        }
        func appendString(_ type: UInt8, _ content: some Collection<UInt8>) {
            let (width, length) = Self.minimal(UInt64(content.count))
            start(type + width)
            bytes += length
            bytes += content
        }
        switch self {
        case .int(let value):
            let width: UInt8 =
                Int8(exactly: value) != nil
                ? 0 : Int16(exactly: value) != nil ? 1 : Int32(exactly: value) != nil ? 2 : 3
            start(width)
            bytes += UInt64(bitPattern: value).littleEndianBytes.prefix(1 << Int(width))
        case .uint(let value):
            let (width, encoded) = Self.minimal(value)
            start(0x04 + width)
            bytes += encoded
        case .bool(let value): start(value ? 0x09 : 0x08)
        case .float(let value):
            start(0x0a)
            bytes += value.bitPattern.littleEndianBytes
        case .double(let value):
            start(0x0b)
            bytes += value.bitPattern.littleEndianBytes
        case .string(let value): appendString(0x0c, value.utf8)
        case .bytes(let value): appendString(0x10, value)
        case .null: start(0x14)
        case .structure(let members):
            start(0x15)
            for member in members { member.value.append(tag: member.tag, to: &bytes) }
            bytes.append(0x18)
        case .array(let values):
            start(0x16)
            for value in values { value.append(tag: .anonymous, to: &bytes) }
            bytes.append(0x18)
        case .list(let members):
            start(0x17)
            for member in members { member.value.append(tag: member.tag, to: &bytes) }
            bytes.append(0x18)
        }
    }

    private static func minimal(_ value: UInt64) -> (width: UInt8, bytes: ArraySlice<UInt8>) {
        let width: UInt8 = value <= 0xff ? 0 : value <= 0xffff ? 1 : value <= 0xffff_ffff ? 2 : 3
        return (width, value.littleEndianBytes.prefix(1 << Int(width)))
    }
}

// MARK: Decoding

extension TLVValue {
    /// Reads one element, whose tag is ignored, that must take up all of `bytes`.
    public init(decoding bytes: [UInt8]) throws(TLVError) {
        var reader = ByteReader(bytes)
        guard let element = try Self.element(&reader, depth: 0) else { throw .invalidElement }
        guard reader.rest.isEmpty else { throw .trailingBytes }
        self = element.value
    }

    /// The next element, or `nil` at the end of a container.
    private static func element(_ reader: inout ByteReader, depth: Int) throws(TLVError) -> TLVElement? {
        guard depth <= maximumDepth else { throw .tooDeep }
        let control = try require(reader.read(UInt8.self))
        let type = control & 0x1f
        if control == 0x18 { return nil }

        let tag: TLVTag
        switch control >> 5 {
        case 0: tag = .anonymous
        case 1: tag = .context(try require(reader.read()))
        case 2: tag = .common(UInt32(try require(reader.read(UInt16.self))))
        case 3: tag = .common(try require(reader.read()))
        case 4: tag = .implicit(UInt32(try require(reader.read(UInt16.self))))
        case 5: tag = .implicit(try require(reader.read()))
        default:
            let vendor = try require(reader.read(UInt16.self))
            let profile = try require(reader.read(UInt16.self))
            let number =
                control >> 5 == 6
                ? UInt32(try require(reader.read(UInt16.self))) : try require(reader.read(UInt32.self))
            tag = .fullyQualified(vendor: vendor, profile: profile, tag: number)
        }

        let value: TLVValue
        switch type {
        case 0x00: value = .int(Int64(Int8(bitPattern: try require(reader.read()))))
        case 0x01: value = .int(Int64(Int16(bitPattern: try require(reader.read()))))
        case 0x02: value = .int(Int64(Int32(bitPattern: try require(reader.read()))))
        case 0x03: value = .int(Int64(bitPattern: try require(reader.read())))
        case 0x04...0x07: value = .uint(try unsigned(&reader, width: type & 3))
        case 0x08: value = .bool(false)
        case 0x09: value = .bool(true)
        case 0x0a: value = .float(Float(bitPattern: try require(reader.read())))
        case 0x0b: value = .double(Double(bitPattern: try require(reader.read())))
        case 0x0c...0x13:
            guard let count = Int(exactly: try unsigned(&reader, width: type & 3)) else { throw .invalidElement }
            let content = try require(reader.take(count))
            if type >= 0x10 {
                value = .bytes(Array(content))
            } else {
                // Decoding repairs malformed text, which then no longer has the same bytes.
                let text = String(decoding: content, as: UTF8.self)
                guard text.utf8.elementsEqual(content) else { throw .invalidElement }
                value = .string(text)
            }
        case 0x14: value = .null
        case 0x15, 0x16, 0x17:
            var members: [TLVElement] = []
            while let member = try element(&reader, depth: depth + 1) { members.append(member) }
            switch type {
            case 0x15: value = .structure(members)
            case 0x16: value = .array(members.map(\.value))
            default: value = .list(members)
            }
        default: throw .invalidElement
        }
        return TLVElement(tag: tag, value: value)
    }

    private static func unsigned(_ reader: inout ByteReader, width: UInt8) throws(TLVError) -> UInt64 {
        UInt64(littleEndian: try require(reader.take(1 << Int(width))))
    }

    private static func require<T>(_ value: T?) throws(TLVError) -> T {
        guard let value else { throw .truncated }
        return value
    }
}
