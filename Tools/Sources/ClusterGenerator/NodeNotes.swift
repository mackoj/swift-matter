extension Generator {
    /// The clusters that the library has from here.
    static let notes: [ClusterNotes] =
        lights + protocolClusters + everyNode + settings + power + diagnostics + updates
        + relations + sensors + closures + [doorLock] + climate + appliances + energy + television + cameras
        + networkGear

    /// What any node can have, whatever it does.
    private static let everyNode = [
        ClusterNotes(
            source: "FixedLabel",
            doc: "Fixed Label (core specification, section 9.8): words that the maker put on an endpoint.",
            attributes: ["labelList": "Such as `room` and `kitchen`."],
            types: ["LabelStruct": label]),
        ClusterNotes(
            source: "UserLabel",
            doc: "User Label (core specification, section 9.9): words that the owner puts on an endpoint.",
            attributes: ["labelList": "Such as `room` and `kitchen`. Four at least fit."],
            types: ["LabelStruct": label]),
    ]

    private static let label = TypeNote(
        doc: "A word, and what it is about.",
        fields: ["label": .init(doc: "16 bytes at most."), "value": .init(doc: "16 bytes at most.")])
}
