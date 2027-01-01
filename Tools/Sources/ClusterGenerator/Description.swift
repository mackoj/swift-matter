// What a `.matter` file of the SDK says, as it says it.

/// The whole file.
struct Description: Equatable {
    /// The types that several clusters use.
    var types = Types()
    var clusters: [ClusterDescription] = []
}

struct Types: Equatable {
    var enums: [EnumDescription] = []
    var bitmaps: [EnumDescription] = []
    var structs: [StructDescription] = []
}

struct ClusterDescription: Equatable {
    var name: String
    var id: UInt64
    var qualities: Set<String>
    var revision: UInt64 = 1
    var types = Types()
    var attributes: [FieldDescription] = []
    var commands: [CommandDescription] = []
    var events: [EventDescription] = []
}

/// An enumeration, or a bitmap, whose values are masks.
struct EnumDescription: Equatable {
    struct Value: Equatable {
        var name: String
        var value: UInt64
    }
    var name: String
    /// Such as `enum8`.
    var storage: String
    var values: [Value]
}

/// An attribute, or a field of a structure, a command or an event.
struct FieldDescription: Equatable {
    var name: String
    var id: UInt64
    var type: String
    var isList = false
    /// Such as `optional`, `nullable` and `readonly`.
    var qualities: Set<String> = []
    /// Such as `write: manage`.
    var access: [String: String] = [:]
}

struct StructDescription: Equatable {
    var name: String
    var qualities: Set<String> = []
    /// The command it is, for the fields of a response.
    var responseID: UInt64?
    var fields: [FieldDescription]
}

struct CommandDescription: Equatable {
    var name: String
    var id: UInt64
    var qualities: Set<String>
    var request: String?
    /// `DefaultSuccess` for a mere status.
    var response: String
}

struct EventDescription: Equatable {
    var name: String
    var id: UInt64
    var qualities: Set<String>
    var priority: String
    var fields: [FieldDescription]
}
