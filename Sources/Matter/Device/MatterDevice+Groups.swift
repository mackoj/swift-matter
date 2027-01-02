/// A group that some endpoints of the device are in.
struct EndpointGroup: Hashable, Sendable {
    var fabric: FabricIndex
    var id: GroupID
    var name: String
    var endpoints: [EndpointID]

    /// As in the GroupTable attribute.
    var tlv: TLVValue { .fields([1: id.tlv, 2: endpoints.tlv, 3: name.tlv, 0xfe: fabric.tlv]) }

    init(tlv: TLVValue) throws(TLVError) {
        id = try GroupID(tlv: tlv.field(1))
        endpoints = try [EndpointID](tlv: tlv.field(2))
        name = try tlv.field(3).text()
        fabric = try FabricIndex(tlv: tlv.field(0xfe))
    }

    init(fabric: FabricIndex, id: GroupID, name: String, endpoints: [EndpointID]) {
        self.fabric = fabric
        self.id = id
        self.name = name
        self.endpoints = endpoints
    }

    /// The group with these endpoints only, or `nil` when it has none left.
    func keeping(where isKept: (EndpointID) -> Bool) -> EndpointGroup? {
        var group = self
        group.endpoints.removeAll { !isKept($0) }
        return group.endpoints.isEmpty ? nil : group
    }
}

/// Group Key Management (core specification, section 11.2) and what the Groups cluster does.
extension MatterDevice {
    static let groupKeyMapPath = AttributePath(endpoint: 0, cluster: 0x003f, attribute: 0x0000)
    private static let groupTablePath = AttributePath(endpoint: 0, cluster: 0x003f, attribute: 0x0001)

    /// Groups for each fabric.
    private static func maximumGroups(_ endpoints: [DeviceEndpoint]) -> Int {
        4 * endpoints.count { endpoint in endpoint.clusters.contains { $0.id == Groups.id } }
    }

    static func groupKeyManagement(_ endpoints: [DeviceEndpoint]) -> ClusterServer {
        let maximumGroups = maximumGroups(endpoints)
        // The identity protection key is one of them.
        let maximumKeySets = maximumGroups == 0 ? 1 : 3
        var cluster = ClusterServer(id: 0x003f, revision: 2)
        cluster.attributes[0x0000] = ClusterServer.AttributeServer(
            source: .stored(.array([])), writePrivilege: .manage, isPersistent: true, sensitiveFields: [],
            validate: { value in
                let entries = try value.elements()
                guard entries.count <= maximumGroups else { throw InteractionStatus.resourceExhausted }
                for entry in entries {
                    guard try entry.field(1).unsigned(UInt16.self) != 0, try entry.field(2).unsigned(UInt16.self) != 0
                    else { throw InteractionStatus.constraintError }
                }
                guard Set(entries).count == entries.count else { throw InteractionStatus.constraintError }
            })
        cluster.add(0x0001, sensitive: []) { device, _ in .array(device.groups.map(\.tlv)) }
        cluster.add(0x0002, .uint(UInt64(maximumGroups)))
        cluster.add(0x0003, .uint(UInt64(maximumKeySets)))
        cluster.on(0x00, isFabricScoped: true) { fields, context in
            try await context.device.writeKeySet(fields.field(0), maximum: maximumKeySets, context: context)
            return nil
        }
        cluster.on(0x01, response: 0x02, isFabricScoped: true) { fields, context in
            let id = try fields.field(0).unsigned(UInt16.self)
            let sets = try await context.device.keySets(context)
            guard case .structure(let members)? = sets[id] else { throw InteractionStatus.notFound }
            // The keys never leave the device.
            let hidden = members.map {
                [2, 4, 6].map(TLVTag.context).contains($0.tag) ? TLVElement(tag: $0.tag, value: .null) : $0
            }
            return .fields([0: .structure(hidden)])
        }
        cluster.on(0x03, isFabricScoped: true) { fields, context in
            try await context.device.removeKeySet(fields.field(0).unsigned(), context: context)
            return nil
        }
        cluster.on(0x04, response: 0x05, isFabricScoped: true) { _, context in
            .fields([0: Array(try await context.device.keySets(context).keys).sorted().tlv])
        }
        return cluster
    }

    // MARK: Keys

    func fabric(_ context: CommandContext) throws -> FabricIndex {
        guard let fabric = context.fabric else { throw InteractionStatus.unsupportedAccess }
        return fabric
    }

    private func keySets(_ context: CommandContext) throws -> [UInt16: TLVValue] {
        groupKeySets[try fabric(context)] ?? [:]
    }

    /// Checks a key set a client writes, and returns its fields alone.
    private static func validated(_ set: TLVValue) throws -> TLVValue {
        guard try set.field(1).unsigned(UInt8.self) <= 1 else { throw InteractionStatus.constraintError }
        // Cache-and-sync asks the sender for its counter, which neither the library nor the SDK does.
        guard set[1] == .uint(0) else { throw InteractionStatus.invalidCommand }
        var previousStart: UInt64 = 0
        var isComplete = false
        for tag in [2, 4, 6] as [UInt8] {
            let key = set[tag] ?? .null
            let start = set[tag + 1] ?? .null
            if key == .null, start == .null, tag != 2 {
                isComplete = true
                continue
            }
            // The keys are in the order they start, without a gap.
            guard key != .null, start != .null, !isComplete, try start.unsigned(UInt64.self) > previousStart else {
                throw InteractionStatus.invalidCommand
            }
            guard try key.octets().count == 16 else { throw InteractionStatus.constraintError }
            previousStart = try start.unsigned()
        }
        return .fields([
            0: try set.field(0), 1: set[1], 2: set[2], 3: set[3], 4: set[4] ?? .null, 5: set[5] ?? .null,
            6: set[6] ?? .null, 7: set[7] ?? .null,
        ])
    }

    private func writeKeySet(_ fields: TLVValue, maximum: Int, context: CommandContext) async throws {
        let index = try fabric(context)
        let id = try fields.field(0).unsigned(UInt16.self)
        let set = try Self.validated(fields)
        guard let position = fabrics.firstIndex(where: { $0.index == index }) else { throw InteractionStatus.notFound }
        let sets = groupKeySets[index] ?? [:]
        guard sets[id] != nil || sets.count < maximum else { throw InteractionStatus.resourceExhausted }
        if id == 0 {
            let old = fabrics[position]
            fabrics[position] = try Fabric(
                index: old.index, root: old.root, intermediate: old.intermediate, certificate: old.certificate,
                key: old.key, epochKey: set.field(2).octets(count: 16), vendorID: old.vendorID, label: old.label)
        }
        groupKeySets[index, default: [:]][id] = set
        await updateGroups()
        try await save()
    }

    private func removeKeySet(_ id: UInt16, context: CommandContext) async throws {
        // The identity protection key stays.
        guard id != 0 else { throw InteractionStatus.invalidCommand }
        let index = try fabric(context)
        guard groupKeySets[index]?.removeValue(forKey: id) != nil else { throw InteractionStatus.notFound }
        removeKeyMapEntries { $0[0xfe] == index.tlv && $0[2] == id.tlv }
        await updateGroups()
        try await save()
    }

    private var groupKeyMap: [TLVValue] { (try? values[Self.groupKeyMapPath]?.elements()) ?? [] }

    private func removeKeyMapEntries(where isRemoved: (TLVValue) -> Bool) {
        setValue(.array(groupKeyMap.filter { !isRemoved($0) }), at: Self.groupKeyMapPath)
    }

    /// The key sets of a group.
    private func keySets(of group: GroupID, fabric: FabricIndex) -> [(id: UInt16, set: TLVValue)] {
        groupKeyMap.filter { $0[0xfe] == fabric.tlv && $0[1] == group.tlv }.compactMap { entry in
            guard let id = try? entry.field(2).unsigned(UInt16.self), let set = groupKeySets[fabric]?[id] else {
                return nil
            }
            return (id, set)
        }
    }

    // MARK: Groups

    /// Whether the endpoint can be in groups.
    func hasGroups(_ endpoint: EndpointID) -> Bool { cluster(Groups.id, on: endpoint) != nil }

    /// The groups the endpoint of a command is in, for the fabric that sent it.
    func groups(of context: CommandContext) throws -> [EndpointGroup] {
        let index = try fabric(context)
        return groups.filter { $0.fabric == index && $0.endpoints.contains(context.endpoint) }
    }

    func addGroup(_ id: GroupID, name: String, context: CommandContext) async throws -> InteractionStatus {
        let index = try fabric(context)
        guard id != 0, name.utf8.count <= 16 else { return .constraintError }
        guard !keySets(of: id, fabric: index).isEmpty else { return .unsupportedAccess }
        if let position = groups.firstIndex(where: { $0.fabric == index && $0.id == id }) {
            groups[position].name = name
            if !groups[position].endpoints.contains(context.endpoint) {
                groups[position].endpoints.append(context.endpoint)
            }
        } else {
            guard groups.count(where: { $0.fabric == index }) < Self.maximumGroups(Array(endpoints.values)) else {
                return .resourceExhausted
            }
            groups.append(EndpointGroup(fabric: index, id: id, name: name, endpoints: [context.endpoint]))
        }
        try await saveGroups()
        return .success
    }

    func viewGroup(_ id: GroupID, context: CommandContext) throws -> Groups.ViewGroup.Response {
        let group = try groups(of: context).first { $0.id == id }
        let status: InteractionStatus = id == 0 ? .constraintError : group == nil ? .notFound : .success
        return Groups.ViewGroup.Response(status: status, group: id, name: group?.name ?? "")
    }

    func removeGroup(_ id: GroupID, context: CommandContext) async throws -> InteractionStatus {
        guard id != 0 else { return .constraintError }
        guard try groups(of: context).contains(where: { $0.id == id }) else { return .notFound }
        try await removeGroups(context) { $0 == id }
        return .success
    }

    func removeAllGroups(_ context: CommandContext) async throws { try await removeGroups(context) { _ in true } }

    private func removeGroups(_ context: CommandContext, where isRemoved: (GroupID) -> Bool) async throws {
        let index = try fabric(context)
        groups = groups.compactMap { group in
            guard group.fabric == index, isRemoved(group.id) else { return group }
            return group.keeping { $0 != context.endpoint }
        }
        removeScenes {
            $0.fabric == index && $0.endpoint == context.endpoint && $0.group != 0 && isRemoved($0.group)
        }
        try await saveGroups()
    }

    private func saveGroups() async throws {
        markChanged(Self.groupTablePath)
        await updateGroups()
        try await save()
    }

    /// Forgets the keys and the groups of a fabric that leaves. ``updateGroups()`` must follow.
    func forgetGroups(of fabric: FabricIndex) {
        forgetScenes(of: fabric)
        groupKeySets[fabric] = nil
        removeKeyMapEntries { $0[0xfe] == fabric.tlv }
        guard groups.contains(where: { $0.fabric == fabric }) else { return }
        groups.removeAll { $0.fabric == fabric }
        markChanged(Self.groupTablePath)
    }

    /// Listens to the groups the device is in now, with the keys it has now.
    func updateGroups() async {
        // One at a time, so that the last one is the one that stays.
        let previous = groupUpdate
        let update = Task {
            await previous?.value
            let (sessions, hosts) = groupSessions()
            await layer.setGroups(sessions)
            // Without multicast, as on a host without IPv6, the device still answers what is sent to it alone.
            try? await layer.listen(to: hosts)
        }
        groupUpdate = update
        await update.value
    }

    private func groupSessions() -> (sessions: [MessageLayer.GroupSession], hosts: Set<String>) {
        var sessions: [MessageLayer.GroupSession] = []
        var hosts: Set<String> = []
        for fabric in fabrics {
            var members: [UInt16: Set<GroupID>] = [:]
            for group in groups where group.fabric == fabric.index {
                hosts.insert(fabric.multicastAddress(of: group.id).host)
                for (id, _) in keySets(of: group.id, fabric: fabric.index) { members[id, default: []].insert(group.id) }
            }
            for (id, groups) in members {
                guard let set = groupKeySets[fabric.index]?[id] else { continue }
                // The library reads no clock: every key of the set is good.
                for epochKey in [2, 4, 6].compactMap({ try? set[$0]?.octets(count: 16) }) {
                    sessions.append(
                        MessageLayer.GroupSession(
                            fabric: fabric.index, keySet: id,
                            key: GroupKey(epochKey: epochKey, compressedFabricID: fabric.compressedID), groups: groups))
                }
            }
        }
        return (sessions, hosts)
    }
}
