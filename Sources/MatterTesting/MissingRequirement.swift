public import Matter

/// Something that Matter 1.6.1 requires of an endpoint, and that its description lacks.
public struct MissingRequirement: Hashable, Sendable, CustomStringConvertible {
    public let cluster: ClusterID
    /// The attribute that the cluster lacks, if it is that.
    public let attribute: AttributeID?
    /// The command that the cluster lacks, if it is that.
    public let command: CommandID?
    /// The type of device that requires it, or `nil` when the cluster itself does.
    public let deviceType: DeviceTypeID?
    /// Words for the log of a test: `Dimmable Light requires the cluster Scenes Management (0x62)`.
    public let description: String
}

extension DeviceEndpoint {
    /// What the specification requires of this endpoint and its description lacks: the clusters and the commands of its
    /// device types, and the attributes of its clusters.
    ///
    /// ```swift
    /// #expect(endpoint.missingRequirements.isEmpty)
    /// ```
    ///
    /// It knows what is required whatever the features, for the standard device types and clusters of Matter 1.6.1. What a
    /// feature requires, and what a device must not have, only the conformance tests of the Matter SDK tell.
    public var missingRequirements: [MissingRequirement] {
        var missing: [MissingRequirement] = []
        for type in deviceTypes.map(\.id) {
            let name = Requirements.name(of: type) ?? "\(type)"
            for id in Requirements.clusters(of: type) {
                let cluster = Requirements.name(of: id) ?? "\(id)"
                guard let server = clusters.first(where: { $0.id == id }) else {
                    missing.append(
                        .init(
                            cluster: id, attribute: nil, command: nil, deviceType: type,
                            description: "\(name) requires the cluster \(cluster) (\(id))"))
                    continue
                }
                for command in Requirements.commands(of: id, for: type) where !server.has(command) {
                    let title = Requirements.name(of: command, in: id) ?? "\(command)"
                    missing.append(
                        .init(
                            cluster: id, attribute: nil, command: command, deviceType: type,
                            description: "\(name) requires the command \(title) (\(command)) of \(cluster)"))
                }
            }
        }
        for server in clusters {
            for attribute in Requirements.attributes(of: server.id) where !server.has(attribute.id) {
                let cluster = Requirements.name(of: server.id) ?? "\(server.id)"
                missing.append(
                    .init(
                        cluster: server.id, attribute: attribute.id, command: nil, deviceType: nil,
                        description: "\(cluster) requires the attribute \(attribute.name) (\(attribute.id))"))
            }
        }
        return missing
    }
}
