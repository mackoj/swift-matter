/// What the SDK's `matter-devices.xml` says of a kind of device.
struct DeviceTypeDescription: Equatable {
    var name: String
    var id: UInt64
    /// `nil` where the SDK doesn't say.
    var revision: UInt64?
    /// The names of the clusters it is about, as people write them.
    var clusters: [String]
    /// Those it must have, each with the commands it must accept.
    var required: [RequiredCluster] = []

    struct RequiredCluster: Equatable {
        var name: String
        var commands: [String]
    }

    /// Reads the file. What isn't a device type of the specification is left out.
    static func all(in text: String) throws -> [DeviceTypeDescription] {
        var types: [DeviceTypeDescription] = []
        for block in text.pieces(from: "<deviceType>", to: "</deviceType>") {
            // One entry only groups others, and has no number.
            guard let number = block.element("deviceId") else { continue }
            guard let name = block.element("typeName"), number.hasPrefix("0x"),
                let id = UInt64(number.dropFirst(2), radix: 16)
            else { throw GeneratorError("a device type has no name, or a strange number: \(number)") }
            // Those of the SDK's own tests.
            guard id < 0x10000 else { continue }
            if types.contains(where: { $0.id == id }) {
                throw GeneratorError("two device types have the number \(number)")
            }
            types.append(
                .init(
                    name: name, id: id, revision: block.element("revision").flatMap { UInt64($0) },
                    clusters: block.pieces(from: "<include cluster=\"", to: "\""),
                    required: block.pieces(from: "<include ", to: "</include>").compactMap { include in
                        let tag = include.prefix { $0 != ">" }
                        guard tag.contains(" server=\"true\""), tag.contains("serverLocked=\"true\""),
                            let name = String(tag).pieces(from: "cluster=\"", to: "\"").first
                        else { return nil }
                        return .init(name: name, commands: include.pieces(from: "<requireCommand>", to: "<"))
                    }))
        }
        guard !types.isEmpty else { throw GeneratorError("there is no device type in the file") }
        return types
    }
}

extension String {
    fileprivate func pieces(from start: String, to end: String) -> [String] {
        var pieces: [String] = []
        var rest = self[...]
        while let first = rest.firstRange(of: start) {
            rest = rest[first.upperBound...]
            guard let last = rest.firstRange(of: end) else { break }
            pieces.append(String(rest[..<last.lowerBound]))
            rest = rest[last.upperBound...]
        }
        return pieces
    }

    /// The text of the first element with this name, whatever its attributes.
    fileprivate func element(_ name: String) -> String? {
        guard let start = firstRange(of: "<\(name)"), let open = self[start.upperBound...].firstIndex(of: ">"),
            let end = self[open...].firstRange(of: "</\(name)>")
        else { return nil }
        return String(self[index(after: open)..<end.lowerBound])
    }
}
