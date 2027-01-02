/// Turns the SDK's description of the clusters into Swift.
public struct Generator {
    private let description: Description
    private let deviceTypes: [DeviceTypeDescription]

    /// - Parameters:
    ///   - source: the text of `controller-clusters.matter`.
    ///   - devices: the text of `matter-devices.xml`, or `nil` to do without the names.
    public init(source: String, devices: String? = nil) throws {
        deviceTypes = try devices.map(DeviceTypeDescription.all) ?? []
        var description = try Parser.parse(source)
        let additions = try Parser.parse(Self.additions)
        if let known = additions.clusters.first(where: { ours in
            description.clusters.contains { $0.name == ours.name || $0.id == ours.id }
        }) {
            throw GeneratorError("the SDK has \(known.name) now: remove it from our additions")
        }
        description.clusters += additions.clusters.map { cluster in
            var cluster = cluster
            cluster.qualities.insert(ClusterWriter.ours)
            return cluster
        }
        description.types.enums += additions.types.enums
        self.description = description
    }

    /// The files of the library's clusters, by path: `Matter/OnOff.swift`.
    public func files() throws -> [String: String] {
        var files = try files(Self.notes, families: Self.families)
        if !deviceTypes.isEmpty {
            files["MatterClusters/Names.swift"] = names()
            var writer = NamesWriter(clusters: description.clusters, deviceTypes: deviceTypes)
            files["MatterTesting/Requirements.swift"] = try writer.requirements()
        }
        return files
    }

    /// The names of everything that the SDK describes, whether the library has a type for it or not.
    func names() -> String {
        var writer = NamesWriter(clusters: description.clusters, deviceTypes: deviceTypes)
        return writer.file()
    }

    func files(_ notes: [ClusterNotes], families: [FamilyNotes] = []) throws -> [String: String] {
        var files: [String: String] = [:]
        func write(_ notes: ClusterNotes, _ family: Family?) throws {
            guard let cluster = description.clusters.first(where: { $0.name == notes.source }) else {
                throw GeneratorError("there is no cluster \(notes.source)")
            }
            var writer = try ClusterWriter(cluster, shared: description.types, notes: notes, family: family)
            files["\(notes.module.rawValue)/\(cluster.name).swift"] = try writer.file()
        }
        for notes in notes { try write(notes, nil) }
        for notes in families {
            let family = try Family(notes, in: description)
            for member in notes.members { try write(member, family) }
            var writer = try ClusterWriter(family.base, shared: description.types, notes: notes.shared, family: family)
            files["\(notes.shared.module.rawValue)/\(notes.name).swift"] = try writer.familyFile(family)
        }
        return files
    }
}

/// Writes one cluster, formatted as `swift-format` wants it.
struct ClusterWriter {
    private let cluster: ClusterDescription
    private var notes: ClusterNotes
    private let family: Family?
    /// Whether what is written is for every cluster of the family, and generic over them: `Owner`.
    private var isGeneric = false
    /// Whether the file is that of the family, and not that of one of its clusters.
    private var isFamily = false
    private let enums: [String: EnumDescription]
    private let bitmaps: [String: EnumDescription]
    private let structs: [String: StructDescription]
    private var lines: [String] = []
    /// The types that what is written needs, in the order they were met.
    private var needed: [String] = []

    /// Marks a cluster that is described in our additions.
    static let ours = "ours"
    /// What every cluster has, and `Cluster` gives.
    private static let globalAttributes: ClosedRange<UInt64> = 0xfff8...0xfffd

    init(_ cluster: ClusterDescription, shared: Types, notes: ClusterNotes, family: Family? = nil) throws {
        self.cluster = cluster
        self.notes = notes
        self.family = family
        // A cluster's own type hides the shared one of the same name.
        func table<Item>(_ own: [Item], _ shared: [Item], _ name: (Item) -> String) -> [String: Item] {
            Dictionary((own + shared).map { (name($0), $0) }) { own, _ in own }
        }
        enums = table(cluster.types.enums, shared.enums, \.name)
        bitmaps = table(cluster.types.bitmaps, shared.bitmaps, \.name)
        structs = table(cluster.types.structs, shared.structs, \.name)
        try checkNotes()
        // A cluster calls what it shares as the others do.
        if let family {
            self.notes.types.merge(family.notes.shared.types) { ours, shared in
                var note = ours
                note.name = shared.name
                note.doc = ours.doc ?? shared.doc
                note.values.merge(shared.values) { ours, _ in ours }
                return note
            }
        }
    }

    mutating func file() throws -> String {
        header()
        document(notes.doc, at: 0)
        write("public enum \(cluster.name): \(family?.notes.clusters ?? "Cluster") {", at: 0)
        if let family, family.sharesFeatures { write("public typealias Features = \(family.notes.name).Features") }
        write("public static let id: ClusterID = \(hex(cluster.id, digits: 4))")
        if family?.sharesFeatures != true { features() }
        try attributes(cluster.attributes.filter { family?.attributes.contains($0.name) != true })
        for command in cluster.commands {
            if let family, family.base.commands.contains(command) {
                share(
                    command.name, notes.commands[command.name]?.doc ?? family.notes.shared.commands[command.name]?.doc)
            } else {
                try self.command(command)
            }
        }
        for event in cluster.events {
            if let family, family.base.events.contains(event) {
                share(event.name, notes.events[event.name]?.doc ?? family.notes.shared.events[event.name]?.doc)
            } else {
                try self.event(event)
            }
        }
        for name in (family?.notes.own ?? []).sorted() { needed.append(name) }
        try types()
        write("}", at: 0)
        return lines.joined(separator: "\n") + "\n"
    }

    /// What the clusters of a family share: the protocol, then the types.
    mutating func familyFile(_ family: Family) throws -> String {
        isFamily = true
        header()
        document(family.notes.doc, at: 0)
        write(
            "public protocol \(family.notes.clusters): Cluster"
                + (family.sharesFeatures ? " where Features == \(family.notes.name).Features {" : " {"), at: 0)
        if family.notes.own.isEmpty { lines[lines.count - 1] += "}" }
        for name in family.notes.own.sorted() {
            document(notes.types[name]?.doc)
            write("associatedtype \(typeName(name)): \(bitmaps[name] == nil ? "ClusterEnumeration" : "ClusterBitmap")")
        }
        if !family.notes.own.isEmpty { write("}", at: 0) }
        write("", at: 0)
        write("extension \(family.notes.clusters) {", at: 0)
        let start = lines.count
        try attributes(cluster.attributes.filter { family.attributes.contains($0.name) }, areComputed: true)
        if lines.count > start { lines.remove(at: start) }
        let aliases = lines.count

        // The types come after the protocol, but say which ones it names.
        let before = lines
        lines = []
        isGeneric = true
        if family.sharesFeatures { features() }
        for command in cluster.commands { try self.command(command) }
        for event in cluster.events { try self.event(event) }
        try types()
        let namespace = lines
        lines = before
        for name in needed {
            write("")
            document("The same for every cluster of the family: see ``\(family.notes.name)/\(typeName(name))``.")
            write("public typealias \(typeName(name)) = \(family.notes.name).\(reference(name, owner: "Self"))")
        }
        if aliases == start, lines.count > aliases { lines.remove(at: aliases) }
        write("}", at: 0)
        write("", at: 0)
        document(notes.doc, at: 0)
        write("public enum \(family.notes.name) {", at: 0)
        lines += namespace.drop { $0.isEmpty }
        write("}", at: 0)
        return lines.joined(separator: "\n") + "\n"
    }

    private mutating func header() {
        let isOurs = cluster.qualities.contains(Self.ours)
        lines =
            isOurs
            ? [
                "// Generated by Tools/generate.sh from our own description of this cluster, which the Matter SDK's leaves out.",
                "// Do not edit.",
            ]
            : [
                "// Generated by Tools/generate.sh from the Matter SDK's description of its clusters. Do not edit.",
                "// That description is Copyright (c) Project CHIP Authors, under the Apache License 2.0: see LICENSE-APACHE.",
            ]
        lines.append("")
        if notes.module != .matter { lines += ["public import Matter", ""] }
    }

    private mutating func types() throws {
        var written: Set<String> = []
        while let name = needed.first(where: { !written.contains($0) }) {
            written.insert(name)
            try type(name)
        }
    }

    /// The name that a cluster gives to a command or an event of its family.
    private mutating func share(_ name: String, _ doc: String?) {
        guard let family else { return }
        write("")
        document(doc)
        write("public typealias \(name) = \(family.notes.name).\(name)<\(cluster.name)>")
    }

    /// A type of the family can't store what is the same for all of its clusters.
    private mutating func constant(_ name: String, _ type: String, _ value: String) {
        write(
            isGeneric
                ? "public static var \(name): \(type) { \(value) }" : "public static let \(name): \(type) = \(value)",
            at: 2)
    }

    private var generic: String { isGeneric ? "<Owner: \(family?.notes.clusters ?? "")>" : "" }

    // MARK: Members

    private mutating func features() {
        guard let features = bitmaps["Feature"], !features.values.isEmpty else { return }
        write("")
        document("What a device can have of this cluster.")
        write("public struct Features: ClusterFeatures {")
        write("public let rawValue: UInt32", at: 2)
        write("public init(rawValue: UInt32) { self.rawValue = rawValue }", at: 2)
        write("")
        bits(features, notes: notes.features)
        write("}")
    }

    private mutating func attributes(_ attributes: [FieldDescription], areComputed: Bool = false) throws {
        let attributes = attributes.filter { !Self.globalAttributes.contains($0.id) }
        if !attributes.isEmpty { write("") }
        for attribute in attributes {
            let note = notes.attributes[attribute.name]
            let (type, _) = try swiftType(of: attribute, override: note?.type)
            document([note?.doc, facts(about: attribute)].compactMap(\.self).joined(separator: " "))
            let isNullable = attribute.qualities.contains("nullable")
            let name = Self.escaped(note?.name ?? Self.lowerCamel(attribute.name))
            let full = "Attribute<\(type)\(isNullable ? "?" : "")>"
            let id = hex(attribute.id, digits: 4)
            if areComputed {
                write("public static var \(name): \(full) { Attribute(\(id)) }")
            } else {
                wrap("public static let \(name) = \(full)(", [id], ")", at: 1, closesApart: false)
            }
        }
    }

    /// What the description says of an attribute that its type doesn't.
    private func facts(about attribute: FieldDescription) -> String? {
        var facts: [String] = []
        if attribute.qualities.contains("provisional") { facts.append("provisional") }
        if attribute.qualities.contains("optional") { facts.append("optional") }
        if !attribute.qualities.contains("readonly") {
            switch attribute.access["write"] {
            case "manage": facts.append("written by who manages the device")
            case "administer": facts.append("written by administrators")
            default: facts.append("writable")
            }
        }
        if attribute.qualities.contains("timedwrite") { facts.append("with a timed write only") }
        guard let first = facts.first else { return nil }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + facts.dropFirst()).joined(separator: ", ") + "."
    }

    private mutating func command(_ command: CommandDescription) throws {
        let note = notes.commands[command.name]
        write("")
        document(note?.doc ?? "The command \(Self.words(command.name)).")
        let request = try command.request.map { try structure($0) }
        let answers = command.response != "DefaultSuccess"
        let isFieldless = request?.fields.isEmpty != false && !answers
        write("public struct \(command.name)\(generic): \(isFieldless ? "FieldlessCommand" : "ClusterCommand") {")
        if answers {
            // A command of this name would hide the response.
            let owner = isGeneric ? family?.notes.name ?? "" : cluster.name
            write("public typealias Response = \(owner).\(reference(command.response))", at: 2)
            need(command.response)
        } else if !isFieldless {
            write("public typealias Response = NoFields", at: 2)
        }
        write("public typealias Cluster = \(qualifiedCluster)", at: 2)
        constant("id", "CommandID", hex(command.id, digits: 2))
        if answers {
            guard let id = try structure(command.response).responseID else {
                throw GeneratorError("\(cluster.name).\(command.response) is not a response")
            }
            constant("responseID", "CommandID?", hex(id, digits: 2))
        }
        if command.qualities.contains("timed") {
            write(isGeneric ? "public static var isTimed: Bool { true }" : "public static let isTimed = true", at: 2)
        }
        if isFieldless {
            write("public init() {}", at: 2)
        } else {
            try members(of: request?.fields ?? [], notes: note?.fields ?? [:], common: notes.fields)
        }
        write("}")
    }

    private mutating func event(_ event: EventDescription) throws {
        let note = notes.events[event.name]
        write("")
        document(note?.doc ?? "The event \(Self.words(event.name)).")
        // A command can have the same name.
        let isTaken = cluster.commands.contains { $0.name == event.name }
        write("public struct \(event.name)\(isTaken ? "Event" : "")\(generic): ClusterEvent {")
        write("public typealias Cluster = \(qualifiedCluster)", at: 2)
        constant("id", "EventID", hex(event.id, digits: 2))
        write(
            isGeneric
                ? "public static var priority: EventPriority { .\(event.priority) }"
                : "public static let priority = EventPriority.\(event.priority)", at: 2)
        try members(of: event.fields, notes: note?.fields ?? [:], common: [:])
        write("}")
    }

    /// A command can have the name of its cluster, as in Identify.
    private var qualifiedCluster: String {
        if isGeneric { return "Owner" }
        let names = cluster.commands.map(\.name) + cluster.events.map(\.name)
        return names.contains(cluster.name) ? "\(notes.module.rawValue).\(cluster.name)" : cluster.name
    }

    // MARK: Types

    private mutating func type(_ name: String) throws {
        let note = notes.types[name]
        let swiftName = typeName(name)
        let words = Self.words(swiftName).lowercased()
        write("")
        if let enumeration = enums[name] {
            document(note?.doc ?? "The values of \(words). Others may come from a newer device.")
            try self.enumeration(enumeration, name: swiftName, note: note)
        } else if let bitmap = bitmaps[name] {
            document(note?.doc ?? "The bits of \(words). Others may come from a newer device.")
            let storage = try integer(bitmap.storage)
            write("public struct \(swiftName): ClusterBitmap {")
            write("public let rawValue: \(storage)", at: 2)
            write("public init(rawValue: \(storage)) { self.rawValue = rawValue }", at: 2)
            if !bitmap.values.isEmpty { write("") }
            bits(bitmap, notes: note?.values ?? [:])
            write("}")
        } else {
            let structure = try structure(name)
            document(note?.doc ?? (structure.responseID == nil ? "The fields of \(words)." : "What the node answers."))
            let isGeneric = isGeneric && family?.generics.contains(name) == true
            write("public struct \(swiftName)\(isGeneric ? generic : ""): TLVConvertible {")
            try members(of: structure.fields, notes: note?.fields ?? [:], common: [:])
            write("}")
        }
    }

    private mutating func enumeration(_ enumeration: EnumDescription, name: String, note: TypeNote?) throws {
        let storage = try integer(enumeration.storage)
        let isClosed = note?.isClosed == true
        if isClosed {
            write("public enum \(name): \(storage), TLVConvertible {")
        } else {
            write("public struct \(name): ClusterEnumeration {")
            write("public let rawValue: \(storage)", at: 2)
            write("public init(rawValue: \(storage)) { self.rawValue = rawValue }", at: 2)
            if !enumeration.values.isEmpty { write("") }
        }
        for value in enumeration.values {
            let valueNote = note?.values[value.name]
            document(valueNote?.doc, at: 2)
            let name = Self.escaped(valueNote?.name ?? Self.valueName(value.name))
            write(
                isClosed
                    ? "case \(name) = \(value.value)" : "public static let \(name) = Self(rawValue: \(value.value))",
                at: 2)
        }
        if isClosed {
            write("")
            write("public var tlv: TLVValue { rawValue.tlv }", at: 2)
            write("public init(tlv: TLVValue) throws(TLVError) {", at: 2)
            write("guard let value = Self(rawValue: try tlv.unsigned()) else { throw .unexpectedValue }", at: 3)
            write("self = value", at: 3)
            write("}", at: 2)
        }
        write("}")
    }

    private mutating func bits(_ bitmap: EnumDescription, notes: [String: ValueNote]) {
        for bit in bitmap.values {
            let note = notes[bit.name]
            document(note?.doc, at: 2)
            let mask =
                bit.value.nonzeroBitCount == 1 ? "1 << \(bit.value.trailingZeroBitCount)" : hex(bit.value, digits: 2)
            write(
                "public static let \(Self.escaped(note?.name ?? Self.valueName(bit.name))) = Self(rawValue: \(mask))",
                at: 2)
        }
    }

    // MARK: Fields

    private struct Member {
        var id: UInt64
        var name: String
        var type: String
        var doc: String?
        var initial: String?
        var isUnlabeled: Bool
        var comesLast: Bool
        var form: FieldNote.Form
        var isOptional: Bool
        var isNullable: Bool
        /// The field has a byte where the type has two.
        var isNarrow: Bool

        var fullType: String { type + (isOptional ? "?" : "") + (isNullable ? "?" : "") }

        var encoded: String {
            switch form {
            case .zero: ".uint(0)"
            case .flag: ".uint(\(name) ? 1 : 0)"
            case .value where isNarrow: "min(\(name).rawValue, 255).tlv"
            case .value: isOptional ? "\(name)?.tlv" : "\(name).tlv"
            }
        }

        var decoded: [String] {
            switch form {
            case .zero: []
            case .flag: ["\(name) = try tlv.field(\(id)).unsigned(UInt8.self) & 1 != 0"]
            case .value where isNarrow:
                ["\(name) = \(type)(rawValue: UInt16(try tlv.field(\(id)).unsigned(UInt8.self)))"]
            case .value where isOptional && isNullable:
                // `nil` is for a field that is absent, and `.some(nil)` for a null.
                ["\(name) = if let value = tlv[\(id)] { .some(try \(type)?(tlv: value)) } else { nil }"]
            case .value where isOptional || isNullable: ["\(name) = try .init(tlv: tlv[\(id)] ?? .null)"]
            case .value: ["\(name) = try .init(tlv: tlv.field(\(id)))"]
            }
        }
    }

    private mutating func members(
        of fields: [FieldDescription], notes: [String: FieldNote], common: [String: FieldNote]
    ) throws {
        if let unknown = notes.keys.sorted().first(where: { name in !fields.contains { $0.name == name } }) {
            throw GeneratorError("\(cluster.name) has a note for \(unknown), which is not a field there")
        }
        var members: [Member] = []
        for field in fields {
            let note = notes[field.name]?.completed(by: common[field.name]) ?? common[field.name] ?? FieldNote()
            // A client leaves it out of what it writes. The fields that are sensitive to the fabric are always there, since
            // the library only asks for what belongs to its own.
            let isIndex = field.id == 254 && field.name == "fabricIndex"
            let isOptional = isIndex || note.mayBeMissing || field.qualities.contains("optional")
            let isNullable = field.qualities.contains("nullable")
            var (type, isNarrow) = ("Bool", false)
            if note.form == .value { (type, isNarrow) = try swiftType(of: field, override: note.type) }
            guard field.id <= 255 else { throw GeneratorError("\(cluster.name): \(field.name) has a tag over 255") }
            if isNarrow, isOptional || isNullable {
                throw GeneratorError("\(cluster.name): \(field.name) can't be both narrow and absent")
            }
            members.append(
                Member(
                    id: field.id, name: Self.escaped(note.name ?? Self.lowerCamel(field.name)), type: type,
                    doc: note.doc, initial: note.initial ?? (isOptional || isNullable ? "nil" : nil),
                    isUnlabeled: note.isUnlabeled, comesLast: note.comesLast, form: note.form, isOptional: isOptional,
                    isNullable: isNullable, isNarrow: isNarrow))
        }
        let shown = members.filter { $0.form != .zero }
        for member in shown {
            document(member.doc, at: 2)
            write("public var \(member.name): \(member.fullType)", at: 2)
        }
        write("")
        initializer(shown.filter { !$0.comesLast } + shown.filter(\.comesLast))

        if members.isEmpty {
            write("public var tlv: TLVValue { .structure([]) }", at: 2)
        } else {
            let items = members.map { "\($0.id): \($0.encoded)" }
            write("public var tlv: TLVValue {", at: 2)
            wrap(".fields([", items, "])", at: 3)
            write("}", at: 2)
        }
        guard !shown.isEmpty else { return write("public init(tlv: TLVValue) {}", at: 2) }
        write("public init(tlv: TLVValue) throws(TLVError) {", at: 2)
        for member in shown { for line in member.decoded { write(line, at: 3) } }
        write("}", at: 2)
    }

    private mutating func initializer(_ members: [Member]) {
        guard !members.isEmpty else { return write("public init() {}", at: 2) }
        let parameters = members.map { member in
            "\(member.isUnlabeled ? "_ " : "")\(member.name): \(member.fullType)"
                + (member.initial.map { " = \($0)" } ?? "")
        }
        wrap("public init(", parameters, ") {", at: 2)
        for member in members { write("self.\(member.name) = \(member.name)", at: 3) }
        write("}", at: 2)
    }

    // MARK: Swift types

    private static let scalars: [String: String] = [
        "boolean": "Bool", "single": "Float", "double": "Double",
        "char_string": "String", "long_char_string": "String",
        "octet_string": "OctetString", "long_octet_string": "OctetString",
        "int8u": "UInt8", "int16u": "UInt16", "int24u": "UInt32", "int32u": "UInt32", "int40u": "UInt64",
        "int48u": "UInt64", "int56u": "UInt64", "int64u": "UInt64",
        "int8s": "Int8", "int16s": "Int16", "int24s": "Int32", "int32s": "Int32", "int40s": "Int64", "int48s": "Int64",
        "int56s": "Int64", "int64s": "Int64",
        "enum8": "UInt8", "enum16": "UInt16", "bitmap8": "UInt8", "bitmap16": "UInt16", "bitmap32": "UInt32",
        "bitmap64": "UInt64",
        "temperature": "Temperature", "percent": "UInt8", "percent100ths": "Percentage",
        "vendor_id": "VendorID", "endpoint_no": "EndpointID", "cluster_id": "ClusterID", "attrib_id": "AttributeID",
        "command_id": "CommandID", "event_id": "EventID", "devtype_id": "DeviceTypeID", "node_id": "NodeID",
        "group_id": "GroupID", "fabric_idx": "FabricIndex", "fabric_id": "FabricID",
        "epoch_s": "EpochSeconds", "epoch_us": "EpochMicroseconds",
        "elapsed_s": "ElapsedSeconds", "systime_us": "UInt64", "systime_ms": "UInt64", "posix_ms": "UInt64",
        "status": "InteractionStatus",
        "voltage_mv": "Voltage", "amperage_ma": "ElectricCurrent", "power_mw": "Power", "power_mvar": "ReactivePower",
        "power_mva": "ApparentPower", "energy_mwh": "Energy", "energy_mvah": "ApparentEnergy",
        "energy_mvarh": "ReactiveEnergy", "money": "Money",
    ]

    /// What the units are made of, for those that a note can give to a plain number.
    private static let rawTypes = [
        "ElapsedSeconds": "UInt32", "WholeSeconds": "UInt16", "Percentage": "UInt16", "Pressure": "Int16",
        "Flow": "UInt16", "Illuminance": "UInt16", "Temperature": "Int16", "Frequency": "Int64",
        "SupplyVoltage": "UInt32", "SupplyCurrent": "UInt32", "BatteryCapacity": "UInt32",
        "VendorID": "UInt16", "CommandID": "UInt32",
    ]

    /// The type without its optionals, and whether the field is narrower than it.
    private mutating func swiftType(
        of field: FieldDescription, override: String?
    ) throws -> (type: String, isNarrow: Bool) {
        let type: String
        if let override {
            // One of the description, where it only has the number, or one of ours.
            let isDescribed = enums[override] != nil || bitmaps[override] != nil
            if isDescribed { need(override) }
            type = isDescribed ? reference(override) : override
            if let raw = Self.rawTypes[override], let described = Self.scalars[field.type], raw != described,
                described != override
            {
                throw GeneratorError(
                    "\(cluster.name): \(field.name) is a \(described), and the raw value of \(override) is a \(raw)")
            }
        } else if let scalar = Self.scalars[field.type] {
            type = scalar
        } else if enums[field.type] != nil || bitmaps[field.type] != nil || structs[field.type] != nil {
            need(field.type)
            type = reference(field.type)
        } else {
            throw GeneratorError("\(cluster.name): \(field.name) is a \(field.type), which has no Swift type yet")
        }
        let isNarrow = override == "TenthsOfSecond" && field.type == "int8u"
        return (field.isList ? "[\(type)]" : type, isNarrow)
    }

    private func integer(_ storage: String) throws -> String {
        guard let type = Self.scalars[storage] else { throw GeneratorError("\(storage) is not an integer") }
        return type
    }

    private func structure(_ name: String) throws -> StructDescription {
        guard let structure = structs[name] else { throw GeneratorError("\(cluster.name) has no structure \(name)") }
        return structure
    }

    private mutating func need(_ name: String) {
        let name = notes.types[name]?.sameAs ?? name
        // Either each cluster has its own, or the family has it.
        if let family, isFamily {
            guard !family.notes.own.contains(name) else { return }
        } else if let family, !family.notes.own.contains(name), isShared(name, family) {
            return
        }
        if !needed.contains(name) { needed.append(name) }
    }

    private func isShared(_ name: String, _ family: Family) -> Bool {
        let types = family.base.types
        return types.enums.contains { $0.name == name } || types.bitmaps.contains { $0.name == name }
            || types.structs.contains { $0.name == name }
    }

    /// How a type is named where it is used.
    private func reference(_ name: String, owner: String = "Owner") -> String {
        guard isGeneric, let family else { return typeName(name) }
        if family.notes.own.contains(name) { return "\(owner).\(typeName(name))" }
        return typeName(name) + (family.generics.contains(name) ? "<\(owner)>" : "")
    }

    private func typeName(_ name: String) -> String {
        let note = notes.types[name]
        if let other = note?.sameAs { return typeName(other) }
        if let name = note?.name { return name }
        let suffix = ["Enum", "Bitmap", "Struct"].first { name.hasSuffix($0) && name.count > $0.count }
        let short = String(name.dropLast(suffix?.count ?? 0))
        // Swift keeps this name for itself.
        if short == "Type" { return "Kind" }
        return takenNames.contains(short) ? name : short
    }

    /// The names that a type can't have without its suffix, since something else in the cluster has them.
    private var takenNames: Set<String> {
        let types = Array(enums.keys) + Array(bitmaps.keys) + Array(structs.keys)
        let short = types.compactMap { name in
            ["Enum", "Bitmap", "Struct"].first { name.hasSuffix($0) }.map { String(name.dropLast($0.count)) }
        }
        let twice = Dictionary(grouping: short) { $0 }.filter { $0.value.count > 1 }.keys
        return Set(cluster.commands.map(\.name) + cluster.events.map(\.name)).union(twice)
            .union([cluster.name, "Features", "Attribute"])
    }

    // MARK: Checks

    /// A note for something that isn't there is a mistake, or the SDK changed a name.
    private func checkNotes() throws {
        func check(_ keys: some Collection<String>, _ names: [String], _ kind: String) throws {
            if let unknown = keys.sorted().first(where: { !names.contains($0) }) {
                throw GeneratorError("\(cluster.name) has a note for the \(kind) \(unknown), which doesn't exist")
            }
        }
        try check(notes.features.keys, bitmaps["Feature"]?.values.map(\.name) ?? [], "feature")
        try check(notes.attributes.keys, cluster.attributes.map(\.name), "attribute")
        try check(notes.commands.keys, cluster.commands.map(\.name), "command")
        try check(notes.events.keys, cluster.events.map(\.name), "event")
        try check(notes.types.keys, Array(enums.keys) + Array(bitmaps.keys) + Array(structs.keys), "type")
        let requests = cluster.commands.compactMap { $0.request.flatMap { structs[$0] } }
        try check(notes.fields.keys, requests.flatMap { $0.fields.map(\.name) }, "field")
        for (name, note) in notes.types {
            let values = enums[name]?.values ?? bitmaps[name]?.values ?? []
            try check(note.values.keys, values.map(\.name), "value of \(name)")
            guard let other = note.sameAs else { continue }
            guard let ours = enums[name], let theirs = enums[other], ours.storage == theirs.storage,
                ours.values.allSatisfy(theirs.values.contains)
            else { throw GeneratorError("\(cluster.name): \(other) can't stand for \(name)") }
        }
    }

    // MARK: Text

    private mutating func write(_ line: String, at depth: Int = 1) {
        lines.append(line.isEmpty ? "" : String(repeating: "    ", count: depth) + line)
    }

    private mutating func document(_ text: String?, at depth: Int = 1) {
        guard let text, !text.isEmpty else { return }
        let width = 120 - 4 * depth - 4
        var line = ""
        for word in text.split(separator: " ") {
            if !line.isEmpty, line.count + 1 + word.count > width {
                write("/// \(line)", at: depth)
                line = ""
            }
            line += (line.isEmpty ? "" : " ") + word
        }
        write("/// \(line)", at: depth)
    }

    /// On one line if it fits, and otherwise as many items a line as fit.
    private mutating func wrap(
        _ start: String, _ items: [String], _ end: String, at depth: Int, closesApart: Bool = true
    ) {
        let whole = start + items.joined(separator: ", ") + end
        if 4 * depth + whole.count <= 120 { return write(whole, at: depth) }
        write(start, at: depth)
        let isCollection = end.hasPrefix("]")
        var line = ""
        for (index, item) in items.enumerated() {
            let item = item + (index < items.count - 1 || isCollection ? "," : "")
            if !line.isEmpty, 4 * (depth + 1) + line.count + 1 + item.count > 120 {
                write(line, at: depth + 1)
                line = ""
            }
            line += (line.isEmpty ? "" : " ") + item
        }
        guard closesApart else { return write(line + end, at: depth + 1) }
        write(line, at: depth + 1)
        write(end, at: depth)
    }

    private func hex(_ value: UInt64, digits: Int) -> String {
        let text = String(value, radix: 16)
        return "0x" + String(repeating: "0", count: max(digits - text.count, 0)) + text
    }

    private static func escaped(_ name: String) -> String {
        let keywords: Set<String> = [
            "as", "break", "case", "catch", "class", "continue", "default", "defer", "do", "else", "enum", "extension",
            "false", "for", "func", "guard", "if", "import", "in", "init", "internal", "is", "let", "nil", "operator",
            "private", "protocol", "public", "repeat", "return", "self", "static", "struct", "subscript", "super",
            "switch", "throw", "throws", "true", "try", "var", "where", "while",
        ]
        return keywords.contains(name) ? "`\(name)`" : name
    }

    /// `kXY` gives `xy`, and `kOffOnly` gives `offOnly`.
    private static func valueName(_ name: String) -> String {
        let isPrefixed = name.hasPrefix("k") && name.dropFirst().first?.isLowercase == false
        let name = lowerCamel(isPrefixed ? String(name.dropFirst()) : name)
        return name.first?.isNumber == true ? "_" + name : name
    }

    /// Lowers the capitals at the start, but for one that starts the next word: `WiFi`, `URLPath`, `XY`, `CR2`.
    static func lowerCamel(_ name: String) -> String {
        let capitals = name.prefix { $0.isUppercase }.count
        let startsWord = name.dropFirst(capitals).first?.isLowercase == true
        let count = capitals > 1 && startsWord ? capitals - 1 : capitals
        return name.prefix(count).lowercased() + name.dropFirst(count)
    }

    /// `MoveToLevel` gives `Move To Level`.
    static func words(_ name: String) -> String {
        var words = ""
        let characters = Array(name)
        for (index, character) in characters.enumerated() {
            if index > 0, character.isUppercase,
                characters[index - 1].isLowercase
                    || (index + 1 < characters.count && characters[index + 1].isLowercase)
            {
                words += " "
            }
            words.append(character)
        }
        return words
    }
}
