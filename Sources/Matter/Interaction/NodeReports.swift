/// What a node said of some attributes: a collection of reports, in any order, and a way to look one up.
public struct NodeReports: Hashable, Sendable, RandomAccessCollection {
    private let reports: [AttributeReport]

    init(_ reports: [AttributeReport]) { self.reports = reports }

    public var startIndex: Int { reports.startIndex }
    public var endIndex: Int { reports.endIndex }
    /// - Parameter position: a valid one, from ``startIndex`` up to ``endIndex``.
    public subscript(position: Int) -> AttributeReport { reports[position] }

    /// The value of an attribute, or `nil` when these reports say nothing of it: the node doesn't have it, or you didn't
    /// ask.
    ///
    /// Throws a ``NodeError`` when the node refused to tell it, or when it has another type.
    public func value<C: Cluster, Value>(
        of attribute: Attribute<C, Value>, endpoint: EndpointID
    ) throws(NodeError) -> Value? {
        let path = AttributePath.attribute(attribute, endpoint: endpoint)
        guard let report = reports.last(where: { $0.path == path }) else { return nil }
        return try report.value()
    }
}

/// How many paths a node takes in one request (section 11.1.4.4).
struct PathLimits: Hashable, Sendable {
    /// What any node takes.
    static let least = PathLimits(read: 9, subscribe: 3)

    var read: Int
    var subscribe: Int

    init(read: Int, subscribe: Int) {
        self.read = read
        self.subscribe = subscribe
    }

    /// Reads `CapabilityMinima`. Nodes of earlier versions don't tell these.
    init(tlv: TLVValue) throws(TLVError) {
        read = max(Int(try tlv[4]?.unsigned(UInt16.self) ?? 0), Self.least.read)
        subscribe = max(Int(try tlv[5]?.unsigned(UInt16.self) ?? 0), Self.least.subscribe)
    }
}

/// What to follow, and the same in as many paths as a node takes: a subscription can't be split without limit, as a node
/// has to keep three for a fabric and no more.
struct Followed: Sendable {
    let attributes: [AttributePath]
    let events: [EventPath]

    /// The paths to ask for. They may cover more than what is wanted.
    func paths(atMost limit: Int) -> (attributes: [AttributePath], events: [EventPath]) {
        for width in 0...3 {
            let attributes = Self.distinct(
                attributes.map { path in
                    switch width {
                    case 0: path
                    case 1: AttributePath(endpoint: path.endpoint, cluster: path.cluster)
                    case 2: AttributePath(endpoint: path.endpoint)
                    default: AttributePath()
                    }
                }
            ) { $0.covers($1) }
            let events = Self.distinct(
                events.map { path in
                    switch width {
                    case 0: path
                    case 1: EventPath(endpoint: path.endpoint, cluster: path.cluster, isUrgent: path.isUrgent)
                    case 2: EventPath(endpoint: path.endpoint, isUrgent: path.isUrgent)
                    default: EventPath(isUrgent: path.isUrgent)
                    }
                }
            ) { $0.covers($1) && ($0.isUrgent || !$1.isUrgent) }
            if attributes.count + events.count <= limit { return (attributes, events) }
        }
        return (attributes.isEmpty ? [] : [AttributePath()], events.isEmpty ? [] : [EventPath()])
    }

    private static func distinct<Path: Hashable>(_ paths: [Path], covers: (Path, Path) -> Bool) -> [Path] {
        var kept: [Path] = []
        for path in paths where !kept.contains(where: { covers($0, path) }) {
            kept.removeAll { covers(path, $0) }
            kept.append(path)
        }
        return kept
    }

    /// Leaves out what wasn't asked.
    ///
    /// - Parameter isFirst: the report has all there is, so that what is missing doesn't exist.
    func wanted(_ reports: [AttributeReport], isFirst: Bool) -> [AttributeReport] {
        let kept = reports.filter { report in attributes.contains { $0.covers(report.path) } }
        guard isFirst else { return kept }
        let told = Set(kept.map(\.path))
        let missing = attributes.filter {
            $0.endpoint != nil && $0.cluster != nil && $0.attribute != nil && !told.contains($0)
        }
        return kept + missing.map { AttributeReport(path: $0, result: .failure(.unsupportedAttribute)) }
    }

    func wanted(_ reports: [EventReport]) -> [EventReport] {
        reports.filter { report in events.contains { $0.covers(report.path) } }
    }
}
