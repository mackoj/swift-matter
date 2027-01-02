/// One entry of a device's access control list (section 9.10.5.6).
struct AccessControlEntry: Hashable, Sendable {
    struct Target: Hashable, Sendable {
        var cluster: ClusterID?
        var endpoint: EndpointID?
        var deviceType: DeviceTypeID?
    }

    static let certificateMode: UInt8 = 2
    static let groupMode: UInt8 = 3

    var fabric: FabricIndex
    var privilege: AccessPrivilege
    var mode: UInt8
    /// Nodes or authenticated tags, or groups in the group mode. Empty for every node of the fabric.
    var subjects: [NodeID]
    /// Empty for the whole device.
    var targets: [Target]

    static func administrator(_ subject: NodeID, fabric: FabricIndex) -> AccessControlEntry {
        AccessControlEntry(
            fabric: fabric, privilege: .administer, mode: certificateMode, subjects: [subject], targets: [])
    }

    var tlv: TLVValue {
        .fields([
            1: privilege.rawValue.tlv, 2: mode.tlv, 3: subjects.isEmpty ? .null : subjects.tlv,
            4: targets.isEmpty
                ? .null
                : .array(targets.map { .fields([0: $0.cluster.tlv, 1: $0.endpoint.tlv, 2: $0.deviceType.tlv]) }),
            0xfe: fabric.tlv,
        ])
    }

    /// - Parameter fabric: the fabric that writes the entry, which overrides what it says.
    init(tlv: TLVValue, fabric: FabricIndex? = nil) throws(TLVError) {
        if let fabric { self.fabric = fabric } else { self.fabric = try FabricIndex(tlv: tlv.field(0xfe)) }
        guard let privilege = AccessPrivilege(rawValue: try tlv.field(1).unsigned()) else { throw .unexpectedValue }
        self.privilege = privilege
        mode = try tlv.field(2).unsigned()
        subjects = try [NodeID]?(tlv: tlv[3] ?? .null) ?? []
        targets = []
        guard let list = tlv[4], list != .null else { return }
        for target in try list.elements() {
            targets.append(
                Target(
                    cluster: try .init(tlv: target[0] ?? .null), endpoint: try .init(tlv: target[1] ?? .null),
                    deviceType: try .init(tlv: target[2] ?? .null)))
        }
    }

    init(fabric: FabricIndex, privilege: AccessPrivilege, mode: UInt8, subjects: [NodeID], targets: [Target]) {
        self.fabric = fabric
        self.privilege = privilege
        self.mode = mode
        self.subjects = subjects
        self.targets = targets
    }

    static let maximumSubjects = 4
    static let maximumTargets = 3
    static let maximumEntriesPerFabric = 4

    /// Checks an entry a client writes.
    func validate() throws(InteractionStatus) {
        let isSubjectValid: (NodeID) -> Bool
        switch mode {
        case Self.certificateMode:
            isSubjectValid = { $0.isOperational || ($0.authenticatedTag.map { $0 & 0xffff != 0 } ?? false) }
        case Self.groupMode where privilege != .administer: isSubjectValid = { (1...0xffff).contains($0.rawValue) }
        default: throw .constraintError
        }
        guard subjects.allSatisfy(isSubjectValid),
            targets.allSatisfy({
                ($0.cluster != nil || $0.endpoint != nil || $0.deviceType != nil)
                    && ($0.endpoint == nil || $0.deviceType == nil) && $0.cluster?.isValid ?? true
                    && $0.endpoint != 0xffff && $0.deviceType?.isValid ?? true
            })
        else { throw .constraintError }
        guard subjects.count <= Self.maximumSubjects, targets.count <= Self.maximumTargets else {
            throw .resourceExhausted
        }
    }

    /// Whether the entry lets `peer` use `cluster` on `endpoint`.
    func grants(
        _ required: AccessPrivilege, to peer: SessionPeer, cluster: ClusterID, endpoint: EndpointID,
        deviceTypes: [DeviceTypeID]
    ) -> Bool {
        guard privilege >= required else { return false }
        let isSubject: Bool
        switch peer {
        case .commissioning: isSubject = false
        case .node(let node, let index, let tags):
            isSubject =
                fabric == index && mode == Self.certificateMode
                && (subjects.isEmpty
                    || subjects.contains { subject in
                        guard let wanted = subject.authenticatedTag else { return subject == node }
                        // The same tag, at this version or a later one (section 6.6.2.1.2).
                        return tags.contains { $0 >> 16 == wanted >> 16 && $0 & 0xffff >= wanted & 0xffff }
                    })
        case .group(let group, let index):
            isSubject =
                fabric == index && mode == Self.groupMode
                && (subjects.isEmpty || subjects.contains(NodeID(rawValue: UInt64(group.rawValue))))
        }
        let isTarget =
            targets.isEmpty
            || targets.contains { target in
                target.cluster.map { $0 == cluster } ?? true && target.endpoint.map { $0 == endpoint } ?? true
                    && target.deviceType.map(deviceTypes.contains) ?? true
            }
        return isSubject && isTarget
    }
}
