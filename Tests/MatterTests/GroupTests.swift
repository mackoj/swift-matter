import MatterTestCredentials
import MatterTesting
import Testing

@testable import Matter

private let keyManagement = GroupKeyManagement.id
private let groupKeyMap = GroupKeyManagement.Attribute<[TLVValue]>(GroupKeyManagement.groupKeyMap.id)
private let groupTable = GroupKeyManagement.Attribute<[TLVValue]>(GroupKeyManagement.groupTable.id)
private let accessControlList = AccessControl.Attribute<[TLVValue]>(AccessControl.acl.id)

/// Waits for a state that a message without an answer brings.
func eventually(_ condition: () async throws -> Bool) async throws -> Bool {
    for _ in 0..<200 {
        if try await condition() { return true }
        try await Task.sleep(for: .milliseconds(10))
    }
    return false
}

@Suite(.serialized, .timeLimit(.minutes(1))) struct GroupTests {
    private static func keySet(
        _ id: UInt16, policy: UInt64 = 0, _ keys: (key: [UInt8]?, start: UInt64?)...
    ) -> TLVValue {
        func key(_ position: Int) -> TLVValue {
            position < keys.count ? keys[position].key.map(TLVValue.bytes) ?? .null : .null
        }
        func start(_ position: Int) -> TLVValue {
            position < keys.count ? keys[position].start.map(TLVValue.uint) ?? .null : .null
        }
        return .fields([
            0: id.tlv, 1: .uint(policy), 2: key(0), 3: start(0), 4: key(1), 5: start(1), 6: key(2), 7: start(2),
        ])
    }
    private static let key = [UInt8](repeating: 7, count: 16)

    private func write(_ set: TLVValue, to node: MatterNode) async -> InteractionStatus? {
        await status {
            _ = try await node.invoke(
                CommandPath(endpoint: 0, cluster: keyManagement, command: 0x00), fields: .fields([0: set]))
        }
    }

    private func map(_ entries: (group: UInt16, keySet: UInt16)..., on node: MatterNode) async -> InteractionStatus? {
        await status {
            try await node.write(
                groupKeyMap, entries.map { .fields([1: $0.group.tlv, 2: $0.keySet.tlv]) }, endpoint: 0)
        }
    }

    // MARK: Keys

    /// As the SDK checks them, in `GroupKeyManagementCluster.cpp`.
    @Test func keySetsAreChecked() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        let key = Self.key

        // Then
        #expect(await write(Self.keySet(1, (nil, 1)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, (key, nil)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, (key, 0)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, ([1], 1)), to: node) == .constraintError)
        #expect(await write(Self.keySet(1, (key, 2), (key, 2)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, (key, 2), (key, nil)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, (key, 2), (nil, nil), (key, 3)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, policy: 1, (key, 2)), to: node) == .invalidCommand)
        #expect(await write(Self.keySet(1, policy: 2, (key, 2)), to: node) == .constraintError)
        #expect(await write(Self.keySet(1, (key, 1), (key, 2), (key, 3)), to: node) == .success)
        #expect(await write(Self.keySet(2, (key, 1)), to: node) == .success)
        // The identity protection key is the third.
        #expect(await write(Self.keySet(3, (key, 1)), to: node) == .resourceExhausted)
        #expect(await write(Self.keySet(2, (key, 9)), to: node) == .success)
    }

    @Test func aRemovedKeySetLeavesTheKeyMap() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        #expect(await write(Self.keySet(1, (Self.key, 1)), to: node) == .success)
        #expect(await write(Self.keySet(2, (Self.key, 1)), to: node) == .success)
        #expect(await map((1, 1), (2, 2), (3, 1), on: node) == .success)
        func remove(_ id: UInt16) async -> InteractionStatus? {
            await status {
                _ = try await node.invoke(
                    CommandPath(endpoint: 0, cluster: keyManagement, command: 0x03), fields: .fields([0: id.tlv]))
            }
        }

        // When
        #expect(await remove(1) == .success)

        // Then
        #expect(try await node.read(groupKeyMap, endpoint: 0).map { $0[1] } == [.uint(2)])
        #expect(await remove(1) == .notFound)
        #expect(await remove(0) == .invalidCommand)
    }

    @Test func theKeyMapIsChecked() async throws {
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        #expect(await map((1, 0), on: node) == .constraintError)
        #expect(await map((0, 1), on: node) == .constraintError)
        #expect(await map((1, 1), (1, 1), on: node) == .constraintError)
        #expect(await map((1, 1), (2, 1), (3, 1), (4, 1), on: node) == .success)
        #expect(await map((1, 1), (2, 1), (3, 1), (4, 1), (5, 1), on: node) == .resourceExhausted)
    }

    // MARK: Groups cluster

    /// TC_G_2_2
    @Test func aDeviceKeepsItsGroups() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        #expect(await write(Self.keySet(1, (Self.key, 1)), to: node) == .success)
        #expect(await map((1, 1), (2, 1), (3, 9), on: node) == .success)
        func add(_ id: GroupID, _ name: String) async throws -> InteractionStatus {
            try await node.invoke(Groups.AddGroup(group: id, name: name), endpoint: 1).status
        }

        // Then
        #expect(try await add(1, "One") == .success)
        #expect(try await add(2, "") == .success)
        #expect(try await add(3, "No key") == .unsupportedAccess)
        #expect(try await add(0, "") == .constraintError)
        #expect(try await add(1, "Seventeen letters") == .constraintError)
        #expect(
            try await node.invoke(Groups.ViewGroup(group: 1), endpoint: 1)
                == .init(status: .success, group: 1, name: "One"))
        #expect(
            try await node.invoke(Groups.ViewGroup(group: 3), endpoint: 1)
                == .init(status: .notFound, group: 3, name: ""))
        #expect(try await node.invoke(Groups.GetGroupMembership(), endpoint: 1).groups == [1, 2])
        #expect(try await node.invoke(Groups.GetGroupMembership(groups: [2, 3]), endpoint: 1).groups == [2])
        #expect(try await node.read(groupTable, endpoint: 0).map { $0[2] } == [.array([.uint(1)]), .array([.uint(1)])])
        #expect(try await node.invoke(Groups.RemoveGroup(group: 1), endpoint: 1).status == .success)
        #expect(try await node.invoke(Groups.RemoveGroup(group: 1), endpoint: 1).status == .notFound)
        #expect(try await node.invoke(Groups.RemoveGroup(group: 0), endpoint: 1).status == .constraintError)
        try await node.invoke(Groups.RemoveAllGroups(), endpoint: 1)
        #expect(try await node.read(groupTable, endpoint: 0) == [])
    }

    @Test func aDeviceJoinsAGroupWhileItIdentifiesItself() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        #expect(await write(Self.keySet(1, (Self.key, 1)), to: node) == .success)
        #expect(await map((1, 1), on: node) == .success)

        // When
        try await node.invoke(Groups.AddGroupIfIdentifying(group: 1), endpoint: 1)
        let before = try await node.invoke(Groups.GetGroupMembership(), endpoint: 1).groups
        try await node.invoke(Identify.Identify(time: .seconds(60)), endpoint: 1)
        try await node.invoke(Groups.AddGroupIfIdentifying(group: 1), endpoint: 1)
        let after = try await node.invoke(Groups.GetGroupMembership(), endpoint: 1).groups

        // Then
        #expect(before == [])
        #expect(after == [1])
        #expect(
            await status { try await node.invoke(Groups.AddGroupIfIdentifying(group: 2), endpoint: 1) }
                == .unsupportedAccess)
    }

    // MARK: Messages

    @Test func oneMessageSwitchesTwoLights() async throws {
        // Given
        let home = Home()
        var devices: [MatterDevice] = []
        let controller = try await home.controller()
        let groups = try await MatterGroups(controller: controller, storage: InMemoryStorage())
        let kitchen = try await groups.create(name: "Kitchen")
        for port in [5540, 5541] as [UInt16] {
            let device = try await home.device(port: port, endpoints: [.onOffLight(id: 1), .plug(id: 2)])
            devices.append(device)
            let node = try await controller.commission(
                code: try code(), at: PeerAddress(host: "::1", port: port), attestation: policy)
            try await groups.add(node, endpoint: 1, to: kitchen)
        }
        // The last acknowledgements of the setup may still be on their way.
        for layer in [await controller.layer, await devices[0].layer, await devices[1].layer] {
            #expect(try await eventually { await !layer.hasOpenExchanges })
        }
        let sent = await home.network.log.count

        // When
        try await groups.invoke(OnOff.On(), on: kitchen)

        // Then
        for device in devices {
            #expect(try await eventually { await device.value(of: OnOff.onOff, endpoint: 1) == true })
            #expect(await device.value(of: OnOff.onOff, endpoint: 2) == false)
        }
        // Nobody answers.
        #expect(await home.network.log.count == sent + 1)
    }

    /// A light in a group, and its controller.
    private func member(
        of home: Home, storage: InMemoryStorage = InMemoryStorage()
    ) async throws -> (device: MatterDevice, node: MatterNode, groups: MatterGroups, group: MatterGroup) {
        let device = try await home.device()
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        let groups = try await MatterGroups(controller: controller, storage: storage)
        let group = try await groups.create(name: "Kitchen")
        try await groups.add(node, endpoint: 1, to: group)
        return (device, node, groups, group)
    }

    /// Whether the light does what the group is told.
    private func hears(_ device: MatterDevice, _ groups: MatterGroups, _ group: MatterGroup) async throws -> Bool {
        let level = UInt8.random(in: 2...253)
        try await groups.invoke(LevelControl.MoveToLevelWithOnOff(level: level), on: group)
        for _ in 0..<30 {
            if await device.value(of: LevelControl.currentLevel, endpoint: 1) == level { return true }
            try await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test func aReplayedMessageIsIgnored() async throws {
        // Given
        let home = Home()
        let (device, _, groups, group) = try await member(of: home)
        try await groups.invoke(OnOff.Toggle(), on: group)
        #expect(try await eventually { await device.value(of: OnOff.onOff, endpoint: 1) == true })
        let recorded = try #require(await home.network.log.last { $0.address.host.hasPrefix("ff35") })

        // When
        await home.network.replay(recorded)
        // It is carried out after the replayed one, and by a light that is on only.
        try await groups.invoke(LevelControl.MoveToLevel(level: 77), on: group)

        // Then
        #expect(try await eventually { await device.value(of: LevelControl.currentLevel, endpoint: 1) == 77 })
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
    }

    /// TC_ACE_1_6
    @Test func aGroupNeedsAccess() async throws {
        // Given
        let home = Home()
        let (device, node, groups, group) = try await member(of: home)
        #expect(try await hears(device, groups, group))
        let list = try await node.read(AccessControl.acl, endpoint: 0)

        // When
        try await node.write(AccessControl.acl, MatterGroups.revoking(group.id, in: list), endpoint: 0)

        // Then
        #expect(try await !hears(device, groups, group))
        // An operator manages nothing.
        try await node.write(AccessControl.acl, list, endpoint: 0)
        try await groups.invoke(Groups.RemoveAllGroups(), on: group)
        #expect(try await hears(device, groups, group))
    }

    @Test func groupsOutliveRestarts() async throws {
        // Given
        let home = Home()
        let (deviceStorage, groupStorage) = (InMemoryStorage(), InMemoryStorage())
        let first = try await home.device(storage: deviceStorage)
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        let groups = try await MatterGroups(controller: controller, storage: groupStorage)
        let group = try await groups.create(name: "Kitchen")
        try await groups.add(node, endpoint: 1, to: group)
        #expect(try await hears(first, groups, group))

        // When
        let restored = try await MatterGroups(controller: controller, storage: groupStorage)

        // Then
        #expect(await restored.all == [group])
        // The device heard the counters of the first: the second must go on after them.
        #expect(try await hears(first, restored, group))

        // When
        await first.stop()
        let second = try await home.device(storage: deviceStorage)

        // Then
        #expect(try await hears(second, restored, group))
    }

    @Test func aDeviceThatLeavesAGroupForgetsIt() async throws {
        // Given
        let home = Home()
        let (device, node, groups, group) = try await member(of: home)
        let other = try await groups.create(name: "Other")
        try await groups.add(node, endpoint: 1, to: other)
        // Twice is once.
        try await groups.add(node, endpoint: 1, to: other)
        #expect(try await node.read(groupKeyMap, endpoint: 0).count == 2)
        #expect(try await node.read(accessControlList, endpoint: 0).count == 2)

        // When
        try await groups.remove(node, endpoint: 1, from: group)

        // Then
        #expect(try await !hears(device, groups, group))
        #expect(try await hears(device, groups, other))
        #expect(try await node.read(groupKeyMap, endpoint: 0).map { $0[1] } == [other.id.tlv])

        // When
        try await groups.remove(node, endpoint: 1, from: other)

        // Then
        #expect(await device.groups.isEmpty)
        #expect(await device.groupKeySets[1]?.keys.sorted() == [0])
        // No entry is left without a subject, which would be for every group.
        #expect(try await node.read(accessControlList, endpoint: 0).count == 1)
    }

    @Test func aFabricLeavesWithItsGroups() async throws {
        // Given
        let home = Home()
        let (device, node, _, _) = try await member(of: home)

        // When
        try await node.remove()

        // Then
        #expect(await device.groups.isEmpty)
        #expect(await device.groupKeySets.isEmpty)
        #expect(await device.values[MatterDevice.groupKeyMapPath] == .array([]))
    }

    /// What the fail-safe undoes does not concern the groups of the other fabrics.
    @Test func theFailSafeKeepsGroups() async throws {
        // Given
        let home = Home()
        let (device, node, _, _) = try await member(of: home)
        _ = try await node.invoke(
            CommandPath(endpoint: 0, cluster: 0x0030, command: 0x00), fields: .fields([0: .uint(60), 1: .uint(0)]))

        // When
        #expect(await write(Self.keySet(77, (Self.key, 1)), to: node) == .success)
        await device.expireFailSafe()

        // Then
        #expect(await device.groupKeySets[1]?.count == 3)
        #expect(await device.groups.count == 1)
    }

    /// After a crash, a counter that was used and not saved would be used again.
    @Test func countersAreSetAsideBeforeTheyAreUsed() async throws {
        // Given
        let home = Home()
        let controller = try await home.controller()
        let storage = InMemoryStorage()
        let groups = try await MatterGroups(controller: controller, storage: storage)
        let group = try await groups.create(name: "")
        func saved() async throws -> UInt32 {
            try TLVValue(decoding: #require(await storage.load())).field(1).unsigned()
        }
        let reserve = try await saved()

        // When
        for _ in 0..<1001 { try await groups.invoke(OnOff.On(), on: group) }

        // Then
        #expect(try await saved() > reserve)
    }

    /// The example of `PeerAddress.h` in the SDK: the prefix holds the fabric, and the end the group.
    @Test func groupsHaveTheirOwnAddress() async throws {
        let authority = try FabricAuthority(fabricID: 0x1122_3344_5566_7788, vendorID: .test)
        #expect(
            authority.fabric.multicastAddress(of: 0x0102)
                == PeerAddress(host: "ff35:40:fd11:2233:4455:6677:8800:102", port: 5540))
    }
}
