// What we add to the SDK's description of a cluster: names, units, defaults and documentation, all in our own words. The
// keys are the SDK's names. One that matches nothing stops the generator.

struct ClusterNotes {
    /// The product that a cluster is in. `docs/where-clusters-live.md` says why there are two.
    enum Module: String {
        case matter = "Matter"
        case matterClusters = "MatterClusters"
    }

    /// The SDK's name.
    var source: String
    var module = Module.matterClusters
    var doc: String
    var features: [String: ValueNote] = [:]
    var attributes: [String: AttributeNote] = [:]
    var types: [String: TypeNote] = [:]
    /// What the fields of this name have in common, in every command. A command's own note comes first.
    var fields: [String: FieldNote] = [:]
    var commands: [String: CommandNote] = [:]
    var events: [String: CommandNote] = [:]
}

/// A value of an enumeration or a bit of a bitmap.
struct ValueNote: ExpressibleByStringLiteral {
    var name: String?
    var doc: String?

    init(_ doc: String? = nil, name: String? = nil) {
        self.doc = doc
        self.name = name
    }
    init(stringLiteral doc: String) { self.doc = doc }
}

struct AttributeNote: ExpressibleByStringLiteral {
    var doc: String?
    var name: String?
    /// The Swift type, without the `?` of a nullable value.
    var type: String?

    init(_ doc: String? = nil, name: String? = nil, type: String? = nil) {
        self.doc = doc
        self.name = name
        self.type = type
    }
    init(stringLiteral doc: String) { self.doc = doc }
}

struct TypeNote {
    var doc: String?
    var name: String?
    /// Another of the cluster's types, which stands for this one too.
    var sameAs: String?
    /// A Swift `enum`, which refuses an unknown value. Only for those that 0.6 had: a new one keeps unknown values.
    var isClosed = false
    /// For an enumeration or a bitmap.
    var values: [String: ValueNote] = [:]
    /// For a structure.
    var fields: [String: FieldNote] = [:]
}

struct FieldNote {
    enum Form {
        case value
        /// Always sent as zero, and not shown.
        case zero
        /// The lowest bit of a bitmap that has no other, shown as a Boolean.
        case flag
    }

    var doc: String?
    var name: String?
    /// The Swift type, without the `?` of a nullable value.
    var type: String?
    var initial: String?
    var isUnlabeled = false
    /// The initializer takes it after the others.
    var comesLast = false
    /// A device may leave it out, whatever the description says.
    var mayBeMissing = false
    var form = Form.value

    static let zero = FieldNote(form: .zero)

    /// What this note leaves out, `other` says.
    func completed(by other: FieldNote?) -> FieldNote {
        guard let other else { return self }
        return FieldNote(
            doc: doc ?? other.doc, name: name ?? other.name, type: type ?? other.type,
            initial: initial ?? other.initial,
            isUnlabeled: isUnlabeled || other.isUnlabeled, comesLast: comesLast || other.comesLast,
            mayBeMissing: mayBeMissing || other.mayBeMissing,
            form: form == .value ? other.form : form)
    }
}

struct CommandNote: ExpressibleByStringLiteral {
    var doc: String?
    var fields: [String: FieldNote] = [:]

    init(_ doc: String? = nil, fields: [String: FieldNote] = [:]) {
        self.doc = doc
        self.fields = fields
    }
    init(stringLiteral doc: String) { self.doc = doc }
}
