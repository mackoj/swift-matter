/// Clusters that share a base, such as the modes of an oven and those of a washer. What they have in common is written once:
/// a protocol that each of them conforms to, with the attributes, and a namespace with the types, the commands and the events.
struct FamilyNotes {
    /// The namespace of what is shared, such as `ModeBase`.
    var name: String
    /// The protocol of its clusters, such as `ModeCluster`.
    var clusters: String
    /// For the protocol.
    var doc: String
    /// The types that each cluster has its own of, by the SDK's name.
    var own: Set<String> = []
    /// For an enumeration that some clusters have more values of: the cluster that has them all.
    var widest: [String: String] = [:]
    /// The notes of what is shared. Their source is a cluster that has it all.
    var shared: ClusterNotes
    var members: [ClusterNotes]
}

/// What the clusters of a family turn out to share.
struct Family {
    let notes: FamilyNotes
    /// The cluster that has it all, with the widest enumerations.
    let base: ClusterDescription
    let attributes: Set<String>
    let sharesFeatures: Bool
    /// The types that depend on one that each cluster has its own of.
    let generics: Set<String>

    init(_ notes: FamilyNotes, in description: Description) throws {
        func cluster(_ name: String) throws -> ClusterDescription {
            guard let cluster = description.clusters.first(where: { $0.name == name }) else {
                throw GeneratorError("\(notes.name) needs the cluster \(name), which doesn't exist")
            }
            return cluster
        }
        var base = try cluster(notes.shared.source)
        for (name, source) in notes.widest {
            guard let index = base.types.enums.firstIndex(where: { $0.name == name }),
                let widest = try cluster(source).types.enums.first(where: { $0.name == name })
            else { throw GeneratorError("\(notes.name) has no enumeration \(name)") }
            base.types.enums[index] = widest
        }
        let members = try notes.members.map { try cluster($0.source) }
        for member in members { try Self.check(member, against: base, notes) }

        func storage(_ type: String, _ cluster: ClusterDescription) -> String {
            cluster.types.enums.first { $0.name == type }?.storage ?? type
        }
        attributes = Set(
            base.attributes.filter { ours in
                members.allSatisfy { member in
                    member.attributes.contains {
                        $0.name == ours.name && $0.id == ours.id && $0.isList == ours.isList
                            && $0.qualities.contains("nullable") == ours.qualities.contains("nullable")
                            && storage($0.type, member) == storage(ours.type, base)
                    }
                }
            }.map(\.name))
        func features(_ cluster: ClusterDescription) -> EnumDescription? {
            cluster.types.bitmaps.first { $0.name == "Feature" }
        }
        sharesFeatures = features(base) != nil && members.allSatisfy { features($0) == features(base) }

        var generics: Set<String> = []
        var isComplete = false
        while !isComplete {
            let found = base.types.structs.filter { structure in
                structure.fields.contains { field in
                    let type = notes.shared.types[structure.name]?.fields[field.name]?.type ?? field.type
                    return notes.own.contains(type) || generics.contains(type)
                }
            }.map(\.name)
            isComplete = generics.isSuperset(of: found)
            generics.formUnion(found)
        }
        self.generics = generics
        self.notes = notes
        self.base = base
    }

    /// What has the same name has to be the same thing.
    private static func check(
        _ member: ClusterDescription, against base: ClusterDescription, _ notes: FamilyNotes
    ) throws {
        func check<Item: Equatable>(
            _ items: [Item], _ others: [Item], _ name: (Item) -> String, _ isSame: (Item, Item) -> Bool = { $0 == $1 }
        ) throws {
            for item in items where !notes.own.contains(name(item)) && name(item) != "Feature" {
                guard let other = others.first(where: { name($0) == name(item) }) else { continue }
                guard isSame(item, other) else {
                    throw GeneratorError("\(member.name) has another \(name(item)) than \(base.name)")
                }
            }
        }
        try check(member.types.structs, base.types.structs, \.name)
        try check(member.types.bitmaps, base.types.bitmaps, \.name)
        try check(member.types.enums, base.types.enums, \.name) { ours, all in
            ours.storage == all.storage && ours.values.allSatisfy(all.values.contains)
        }
        try check(member.commands, base.commands, \.name)
        try check(member.events, base.events, \.name)
    }
}
