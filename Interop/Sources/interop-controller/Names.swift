import Matter
import MatterClusters

/// Everything that a node has and the specification numbers must have a name. Returns how many names were looked up.
///
/// The endpoints come from the same reports, and must be those that the node tells when it is asked for them alone.
func nameEverything(of node: MatterNode) async throws -> Int {
    var values: [AttributePath: TLVValue] = [:]
    for report in try await node.read([AttributePath()]) { values[report.path] = try? report.result.get() }
    let endpoints = NodeEndpoint.all(reportedIn: values)
    guard endpoints == (try await node.readEndpoints()) else { throw Failure(step: "find the endpoints in reports") }

    var nameless: Set<String> = []
    for endpoint in endpoints {
        for type in endpoint.deviceTypes where type.id.name == nil { nameless.insert("device type \(type.id)") }
        for tag in endpoint.tags where tag.manufacturer == nil && tag.name == nil { nameless.insert("\(tag)") }
        // The rest is a manufacturer's.
        for cluster in endpoint.clusters.subtracting(ClusterReader.newerClusters)
        where cluster.rawValue < 0x8000 && cluster.name == nil {
            nameless.insert("cluster \(cluster)")
        }
    }
    for path in values.keys {
        guard let cluster = path.cluster, let attribute = path.attribute, cluster.name != nil,
            attribute.rawValue < 0x10000,
            ClusterReader.newer[cluster]?.contains(attribute) != true
        else { continue }
        // The lists of events, which Matter 1.6.1 doesn't have anymore.
        if attribute.rawValue != 0xfffa, attribute.name(in: cluster) == nil {
            nameless.insert("attribute \(attribute) of \(cluster)")
        }
    }
    guard nameless.isEmpty else { throw Failure(step: "name \(nameless.sorted())") }
    return values.count
}
