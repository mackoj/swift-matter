/// Why a file can't be turned into clusters. The generator stops rather than guess.
public struct GeneratorError: Error, Equatable, CustomStringConvertible {
    public var description: String
    init(_ description: String) { self.description = description }
}

/// Reads the language of the SDK's `.matter` files.
struct Parser {
    private struct Token {
        var text: String
        var line: Int
    }

    private var tokens: [Token] = []
    private var position = 0

    static func parse(_ text: String) throws -> Description {
        var parser = Parser()
        try parser.split(text)
        return try parser.file()
    }

    // MARK: Words

    private mutating func split(_ text: String) throws {
        let characters = Array(text.utf8)
        var (index, line) = (0, 1)
        func next(_ offset: Int = 0) -> UInt8? { index + offset < characters.count ? characters[index + offset] : nil }
        func isWord(_ byte: UInt8) -> Bool {
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"):
                true
            default: false
            }
        }
        while let byte = next() {
            let start = index
            if byte == UInt8(ascii: "\n") {
                line += 1
                index += 1
            } else if byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t") || byte == UInt8(ascii: "\r") {
                index += 1
            } else if byte == UInt8(ascii: "/"), next(1) == UInt8(ascii: "/") {
                while let byte = next(), byte != UInt8(ascii: "\n") { index += 1 }
            } else if byte == UInt8(ascii: "/"), next(1) == UInt8(ascii: "*") {
                index += 2
                while let byte = next(), !(byte == UInt8(ascii: "*") && next(1) == UInt8(ascii: "/")) {
                    if byte == UInt8(ascii: "\n") { line += 1 }
                    index += 1
                }
                guard next() != nil else { throw GeneratorError("line \(line): a comment has no end") }
                index += 2
            } else if byte == UInt8(ascii: "\"") {
                repeat { index += 1 } while next() != nil && next() != UInt8(ascii: "\"")
                guard next() != nil else { throw GeneratorError("line \(line): a string has no end") }
                index += 1
                tokens.append(Token(text: String(decoding: characters[start..<index], as: UTF8.self), line: line))
            } else {
                index += 1
                if isWord(byte) { while let byte = next(), isWord(byte) { index += 1 } }
                tokens.append(Token(text: String(decoding: characters[start..<index], as: UTF8.self), line: line))
            }
        }
    }

    private var current: String? { position < tokens.count ? tokens[position].text : nil }

    private func failure(_ expected: String) -> GeneratorError {
        let line = position < tokens.count ? tokens[position].line : tokens.last?.line ?? 0
        return GeneratorError("line \(line): expected \(expected), found '\(current ?? "the end")'")
    }

    private mutating func take(_ text: String) -> Bool {
        guard current == text else { return false }
        position += 1
        return true
    }

    private mutating func expect(_ text: String) throws {
        guard take(text) else { throw failure("'\(text)'") }
    }

    private mutating func name() throws -> String {
        guard let text = current, let first = text.first, first.isLetter || first == "_" else {
            throw failure("a name")
        }
        position += 1
        return text
    }

    private mutating func number() throws -> UInt64 {
        guard let text = current,
            let value = text.hasPrefix("0x") ? UInt64(text.dropFirst(2), radix: 16) : UInt64(text)
        else { throw failure("a number") }
        position += 1
        return value
    }

    /// The words before the one that says what is declared, such as `readonly` before `attribute`.
    private mutating func qualities(_ known: Set<String>) -> Set<String> {
        var found: Set<String> = []
        while let word = current, known.contains(word) {
            found.insert(word)
            position += 1
        }
        return found
    }

    // MARK: Declarations

    private static let maturity: Set<String> = ["provisional", "internal", "deprecated", "stable"]

    private mutating func file() throws -> Description {
        var description = Description()
        while current != nil {
            let qualities = qualities(Self.maturity.union(["shared", "fabric_scoped"]))
            if try type(into: &description.types, qualities: qualities) { continue }
            try expect("cluster")
            description.clusters.append(try cluster(qualities))
        }
        return description
    }

    /// Returns whether there was a type.
    private mutating func type(into types: inout Types, qualities: Set<String>) throws -> Bool {
        if take("enum") {
            types.enums.append(try enumeration())
        } else if take("bitmap") {
            types.bitmaps.append(try enumeration())
        } else if take("struct") {
            let name = try name()
            let responseID = take("=") ? try number() : nil
            types.structs.append(
                StructDescription(name: name, qualities: qualities, responseID: responseID, fields: try fields()))
        } else {
            return false
        }
        return true
    }

    private mutating func enumeration() throws -> EnumDescription {
        let name = try name()
        try expect(":")
        let storage = try self.name()
        try expect("{")
        var values: [EnumDescription.Value] = []
        while !take("}") {
            _ = qualities(Self.maturity)
            let value = try self.name()
            try expect("=")
            values.append(.init(name: value, value: try number()))
            if take("[") { while !take("]") { position += 1 } }
            try expect(";")
        }
        return EnumDescription(name: name, storage: storage, values: values)
    }

    private mutating func fields() throws -> [FieldDescription] {
        try expect("{")
        var fields: [FieldDescription] = []
        while !take("}") { fields.append(try field([])) }
        return fields
    }

    private mutating func field(_ before: Set<String>) throws -> FieldDescription {
        let access = try access()
        let after = qualities(Self.maturity.union(["optional", "nullable", "fabric_sensitive"]))
        let type = try name()
        if take("<") {
            _ = try number()
            try expect(">")
        }
        let name = try name()
        let isList = take("[")
        if isList { try expect("]") }
        try expect("=")
        let id = try number()
        try expect(";")
        return FieldDescription(
            name: name, id: id, type: type, isList: isList, qualities: before.union(after), access: access)
    }

    /// Such as `access(read: manage, write: administer)`.
    private mutating func access() throws -> [String: String] {
        guard take("access") else { return [:] }
        try expect("(")
        var access: [String: String] = [:]
        while !take(")") {
            let operation = try name()
            try expect(":")
            access[operation] = try name()
            _ = take(",")
        }
        return access
    }

    private mutating func cluster(_ qualities: Set<String>) throws -> ClusterDescription {
        let name = try name()
        try expect("=")
        var cluster = ClusterDescription(name: name, id: try number(), qualities: qualities)
        try expect("{")
        let known = Self.maturity.union([
            "readonly", "writeonly", "timedwrite", "nosubscribe", "request", "response", "fabric_scoped", "shared",
            "fabric", "timed", "critical", "info", "debug", "fabric_sensitive",
        ])
        while !take("}") {
            if take("revision") {
                cluster.revision = try number()
                try expect(";")
                continue
            }
            let qualities = self.qualities(known)
            if try type(into: &cluster.types, qualities: qualities) { continue }
            if take("attribute") {
                cluster.attributes.append(try field(qualities))
            } else if take("command") {
                cluster.commands.append(try command(qualities))
            } else if take("event") {
                _ = try access()
                let name = try self.name()
                try expect("=")
                let id = try number()
                guard let priority = ["critical", "info", "debug"].first(where: qualities.contains) else {
                    throw GeneratorError("the event \(cluster.name).\(name) has no priority")
                }
                cluster.events.append(
                    EventDescription(
                        name: name, id: id, qualities: qualities, priority: priority, fields: try fields()))
            } else {
                throw failure("a member of \(cluster.name)")
            }
        }
        return cluster
    }

    private mutating func command(_ qualities: Set<String>) throws -> CommandDescription {
        _ = try access()
        let name = try name()
        try expect("(")
        let request = current == ")" ? nil : try self.name()
        try expect(")")
        try expect(":")
        let response = try self.name()
        try expect("=")
        let id = try number()
        try expect(";")
        return CommandDescription(name: name, id: id, qualities: qualities, request: request, response: response)
    }
}
