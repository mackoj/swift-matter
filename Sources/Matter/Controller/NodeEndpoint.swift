/// One function of a node, such as a lamp of a chandelier, and what it is made of.
public struct NodeEndpoint: Hashable, Sendable, Identifiable {
    public let id: EndpointID
    /// What it is, such as a dimmable light.
    public let deviceTypes: [Descriptor.DeviceType]
    /// What it can do.
    public let clusters: Set<ClusterID>
    /// What tells it apart from its likes: left or right, upstairs, the second button…
    public let tags: [Descriptor.Tag]
    /// The endpoint it is a part of, such as the bridge for a lamp behind it. `nil` for endpoint 0, the node itself.
    public let parent: EndpointID?
    private let features: [ClusterID: UInt32]

    /// The features of a cluster, or `nil` when the endpoint doesn't have it:
    /// `endpoint.features(of: LevelControl.self)?.contains(.lighting)`.
    public func features<C: Cluster>(of cluster: C.Type) -> C.Features? {
        guard clusters.contains(C.id) else { return nil }
        return C.Features(rawValue: features[C.id] ?? 0)
    }

    /// What to ask a node.
    static let paths = [
        AttributePath(cluster: Descriptor.id),
        AttributePath(attribute: .featureMap),
    ]

    /// The endpoints of a node, out of the values that it reported, sorted by number.
    ///
    /// For an app that already follows the whole node, with `node.updates(of: [AttributePath()])`: a node may keep three
    /// subscriptions only, and ``MatterNode/endpoints()`` takes one. An endpoint is left out until the node has told what
    /// it can do.
    ///
    /// - Parameter values: the last value of each attribute, by its whole path, as reports give it.
    public static func all(reportedIn values: [AttributePath: TLVValue]) -> [NodeEndpoint] { all(in: values).endpoints }

    /// Makes the endpoints out of what the node told of ``paths``. `isWhole` is false when it has an endpoint that it told
    /// nothing of yet.
    static func all(in values: [AttributePath: TLVValue]) -> (endpoints: [NodeEndpoint], isWhole: Bool) {
        func value<Value>(of attribute: Descriptor.Attribute<Value>, _ endpoint: EndpointID) -> Value? {
            values[.attribute(attribute, endpoint: endpoint)].flatMap { try? Value(tlv: $0) }
        }
        // Endpoint 0 lists all the others. What is known of one that it no longer lists is out of date.
        let ids = Set([0] + (value(of: Descriptor.parts, 0) ?? [])).sorted()
        let parts = ids.compactMap { id in value(of: Descriptor.parts, id).map { (id, Set($0)) } }
        let endpoints = ids.compactMap { id -> NodeEndpoint? in
            guard let clusters = value(of: Descriptor.serverClusters, id) else { return nil }
            var features: [ClusterID: UInt32] = [:]
            for cluster in clusters {
                features[cluster] = try? values[
                    AttributePath(endpoint: id, cluster: cluster, attribute: .featureMap)]?.unsigned()
            }
            return NodeEndpoint(
                id: id, deviceTypes: value(of: Descriptor.deviceTypes, id) ?? [], clusters: Set(clusters),
                tags: value(of: Descriptor.tags, id) ?? [],
                // All its ancestors list it, and the nearest one has the shortest list.
                parent: parts.filter { $0.0 != id && $0.1.contains(id) }.min { $0.1.count < $1.1.count }?.0,
                features: features)
        }
        return (endpoints, endpoints.count == ids.count)
    }
}

/// Whether a node can be reached.
@nonexhaustive
public enum NodePresence: Hashable, Sendable {
    case reachable
    /// It doesn't answer. The controller tries again at this time, and waits longer after each failure, up to a minute:
    /// ``MatterNode/reconnect()`` tries now.
    case unreachable(nextAttempt: ContinuousClock.Instant)
}
