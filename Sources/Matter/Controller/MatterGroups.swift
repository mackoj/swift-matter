enum AccessControl: Cluster {
    static let id: ClusterID = 0x001f
    static let list = Attribute<[TLVValue]>(0x0000)
}

enum GroupKeyManagement: Cluster {
    static let id: ClusterID = 0x003f
    static let groupKeyMap = Attribute<[TLVValue]>(0x0000)
    static let groupTable = Attribute<[TLVValue]>(0x0001)
}

/// A group of lights, plugs… that one message commands together.
public struct MatterGroup: Hashable, Sendable {
    public let id: GroupID
    public let name: String
}

/// The groups of a controller: makes them, puts devices in them, and commands them all with one message.
///
/// Every member acts at the same time, but none answers: a message may be lost without anyone knowing. Use
/// ``MatterNode/invoke(_:endpoint:)`` when it matters.
///
/// ```swift
/// let groups = try await MatterGroups(controller: controller, storage: storage)
/// let kitchen = try await groups.create(name: "Kitchen")
/// try await groups.add(light, endpoint: 1, to: kitchen)
/// try await groups.invoke(OnOff.On(), on: kitchen)
/// ```
public actor MatterGroups {
    private struct Secret {
        var group: MatterGroup
        var keySet: UInt16
        var epochKey: [UInt8]
    }

    /// What every device accepts for one entry.
    private static let maximumSubjects = 4
    /// Counters set aside at each save.
    private static let counterReserve: UInt32 = 1000

    private let controller: MatterController
    private let storage: any MatterStorage
    private var secrets: [Secret] = []
    /// Receivers ignore a counter they have seen, and one used twice under a key would reveal both messages: it is the
    /// same for all the groups, and never goes back.
    private var counter: UInt32
    /// Counters below this one are known by the storage to be used.
    private var savedCounter: UInt32
    private var saving: Task<Void, any Error>?

    /// Restores the groups made before.
    ///
    /// - Parameters:
    ///   - controller: the one that commands the groups.
    ///   - storage: a place for the groups alone, with their keys. One `MatterGroups` at a time may use it. When it is lost,
    ///     make new groups.
    public init(controller: MatterController, storage: any MatterStorage) async throws {
        self.controller = controller
        self.storage = storage
        guard let bytes = try await storage.load() else {
            counter = .random(in: 1...0x0fff_ffff)
            savedCounter = counter
            return
        }
        do {
            let tlv = try TLVValue(decoding: bytes)
            guard try tlv.field(0).unsigned(UInt8.self) == 1 else { throw MatterError.invalidState }
            savedCounter = try tlv.field(1).unsigned()
            counter = savedCounter
            secrets = try tlv.field(2).elements().map {
                Secret(
                    group: MatterGroup(id: try GroupID(tlv: $0.field(0)), name: try $0.field(1).text()),
                    keySet: try $0.field(2).unsigned(), epochKey: try $0.field(3).octets(count: 16))
            }
        } catch {
            throw MatterError.invalidState
        }
    }

    private func save() async throws {
        let bound = max(savedCounter, counter <= .max - Self.counterReserve ? counter + Self.counterReserve : .max)
        let bytes = TLVValue.fields([
            0: .uint(1), 1: bound.tlv,
            2: .array(
                secrets.map {
                    .fields([0: $0.group.id.tlv, 1: $0.group.name.tlv, 2: $0.keySet.tlv, 3: .bytes($0.epochKey)])
                }),
        ]).encoded()
        let previous = saving
        let storage = storage
        let task = Task {
            _ = await previous?.result
            try await storage.save(bytes)
        }
        saving = task
        try await task.value
        savedCounter = max(savedCounter, bound)
    }

    // MARK: Groups

    /// The groups made with ``create(name:)``.
    public var all: [MatterGroup] { secrets.map(\.group) }

    /// Makes a group, with a key of its own.
    ///
    /// - Parameter name: 16 bytes at most, which devices keep.
    public func create(name: String) async throws -> MatterGroup {
        guard name.utf8.count <= 16 else { throw GroupError.nameTooLong }
        // Groups from 0xff00 are reserved.
        let id = Self.unused(in: 1...0xfeff, secrets.map(\.group.id.rawValue))
        let group = MatterGroup(id: GroupID(rawValue: id), name: name)
        secrets.append(
            Secret(group: group, keySet: Self.unused(in: 1...0xffff, secrets.map(\.keySet)), epochKey: randomBytes(16)))
        do { try await save() } catch {
            secrets.removeAll { $0.group.id == group.id }
            throw error
        }
        return group
    }

    private static func unused(in range: ClosedRange<UInt16>, _ used: [UInt16]) -> UInt16 {
        while true {
            let value = UInt16.random(in: range)
            if !used.contains(value) { return value }
        }
    }

    /// Forgets a group. Remove its members first: they don't hear of it.
    public func delete(_ group: MatterGroup) async throws {
        secrets.removeAll { $0.group.id == group.id }
        try await save()
    }

    private func secret(of group: MatterGroup) throws -> Secret {
        guard let secret = secrets.first(where: { $0.group.id == group.id }) else { throw GroupError.unknownGroup }
        return secret
    }

    // MARK: Members

    /// Puts an endpoint in a group: gives the device the key, lets the group operate it, then adds the endpoint.
    ///
    /// After a failure, call it again: what was done already is done once. A device may take two keys only, and thus be in
    /// two groups: it then refuses the next with ``InteractionStatus/resourceExhausted``. A device with the newer Groupcast
    /// cluster refuses with ``InteractionStatus/invalidInState``.
    public func add(_ node: MatterNode, endpoint: EndpointID, to group: MatterGroup) async throws {
        let secret = try secret(of: group)
        // The key is good from the first microsecond of 2000, the earliest allowed: devices need no clock.
        let keySet = TLVValue.fields([
            0: secret.keySet.tlv, 1: .uint(0), 2: .bytes(secret.epochKey), 3: .uint(1), 4: .null, 5: .null, 6: .null,
            7: .null,
        ])
        _ = try await node.invoke(
            CommandPath(endpoint: 0, cluster: GroupKeyManagement.id, command: 0x00), fields: .fields([0: keySet]))
        let map = try await node.read(GroupKeyManagement.groupKeyMap, endpoint: 0)
        if !map.contains(where: { $0[1] == group.id.tlv && $0[2] == secret.keySet.tlv }) {
            let entry = TLVValue.fields([1: group.id.tlv, 2: secret.keySet.tlv])
            try await node.write(GroupKeyManagement.groupKeyMap, map + [entry], endpoint: 0)
        }
        try await changeAccess(of: node) { try Self.granting(group.id, in: $0) }
        let response = try await node.invoke(Groups.AddGroup(group: group.id, name: group.name), endpoint: endpoint)
        guard response.status == .success else { throw NodeError.refused(response.status, clusterCode: nil) }
    }

    /// Takes an endpoint out of a group. The device forgets the key with its last endpoint.
    public func remove(_ node: MatterNode, endpoint: EndpointID, from group: MatterGroup) async throws {
        let secret = try secret(of: group)
        let response = try await node.invoke(Groups.RemoveGroup(group: group.id), endpoint: endpoint)
        guard [.success, .notFound].contains(response.status) else {
            throw NodeError.refused(response.status, clusterCode: nil)
        }
        guard
            try await !node.read(GroupKeyManagement.groupTable, endpoint: 0).contains(where: { $0[1] == group.id.tlv })
        else {
            return
        }
        try await changeAccess(of: node) { try Self.revoking(group.id, in: $0) }
        do {
            _ = try await node.invoke(
                CommandPath(endpoint: 0, cluster: GroupKeyManagement.id, command: 0x03),
                fields: .fields([0: secret.keySet.tlv]))
        } catch NodeError.refused(.notFound, _) {
            // An earlier call got this far.
        }
    }

    private func changeAccess(of node: MatterNode, _ change: ([TLVValue]) throws -> [TLVValue]) async throws {
        let old = try await node.read(AccessControl.list, endpoint: 0)
        let new = try change(old)
        if new != old { try await node.write(AccessControl.list, new, endpoint: 0) }
    }

    /// Whether an entry is one that `granting` makes: groups that may operate the whole device.
    private static func isForGroups(_ entry: AccessControlEntry) -> Bool {
        entry.mode == AccessControlEntry.groupMode && entry.privilege == .operate && entry.targets.isEmpty
            && !entry.subjects.isEmpty
    }

    /// Groups share an entry, since a device may take four only.
    static func granting(_ group: GroupID, in list: [TLVValue]) throws -> [TLVValue] {
        let subject = NodeID(rawValue: UInt64(group.rawValue))
        var list = list
        let entries = try list.map { try AccessControlEntry(tlv: $0, fabric: 0) }
        if entries.contains(where: { isForGroups($0) && $0.subjects.contains(subject) }) { return list }
        if let position = entries.firstIndex(where: { isForGroups($0) && $0.subjects.count < maximumSubjects }) {
            var entry = entries[position]
            entry.subjects.append(subject)
            list[position] = entry.tlv
        } else {
            list.append(
                AccessControlEntry(
                    fabric: 0, privilege: .operate, mode: AccessControlEntry.groupMode, subjects: [subject],
                    targets: []
                ).tlv)
        }
        return list
    }

    static func revoking(_ group: GroupID, in list: [TLVValue]) throws -> [TLVValue] {
        let subject = NodeID(rawValue: UInt64(group.rawValue))
        return try list.compactMap { item in
            var entry = try AccessControlEntry(tlv: item, fabric: 0)
            guard isForGroups(entry), entry.subjects.contains(subject) else { return item }
            entry.subjects.removeAll { $0 == subject }
            // Without a subject, an entry is for every group.
            return entry.subjects.isEmpty ? nil : entry.tlv
        }
    }

    // MARK: Commands

    /// Sends a command to every member, once. It returns when the message is sent, and throws when it can't be.
    ///
    /// The members on other networks get it only if the routers in between carry multicast.
    public func invoke<Command: ClusterCommand>(_ command: Command, on group: MatterGroup) async throws {
        // A group can't be asked to wait for the command first.
        guard !Command.isTimed else { throw GroupError.needsTimedInteraction }
        try await invoke(Command.Cluster.id, Command.id, fields: command.tlv, on: group)
    }

    /// Sends a command the library has no type for.
    public func invoke(
        _ cluster: ClusterID, _ command: CommandID, fields: TLVValue, on group: MatterGroup
    ) async throws {
        let secret = try secret(of: group)
        guard await !controller.isStopped else { throw NodeError.notRunning }
        guard counter < .max else { throw GroupError.countersExhausted }
        let counter = counter
        self.counter += 1
        if counter >= savedCounter { try await save() }

        let fabric = controller.authority.fabric
        var request = InvokeRequest(
            items: [.init(path: CommandPath(endpoint: 0, cluster: cluster, command: command), fields: fields)])
        request.isForGroup = true
        request.suppressesResponse = true
        let layer = controller.layer
        let message = Message(
            protocolID: ProtocolID.interactionModel, opcode: InteractionOpcode.invokeRequest.rawValue,
            exchangeID: await layer.makeExchangeID(), isFromInitiator: true, needsAcknowledgement: false,
            acknowledged: nil, payload: request.encoded)
        let bytes = try GroupKey(epochKey: secret.epochKey, compressedFabricID: fabric.compressedID)
            .seal(message, from: fabric.nodeID, to: group.id, counter: counter)
        try await layer.send(bytes, to: fabric.multicastAddress(of: group.id))
    }
}
