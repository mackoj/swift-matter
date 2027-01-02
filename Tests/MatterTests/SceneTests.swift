import MatterTesting
import Testing

@testable import Matter

/// What a light remembers for its controllers (application cluster specification, section 1.4).
@Suite(.timeLimit(.minutes(1))) struct SceneTests {
    private typealias Scenes = ScenesManagement
    private let home = Home()

    private func light(
        _ endpoint: DeviceEndpoint = .colorLight(id: 1, isOn: true, level: 200), storage: InMemoryStorage = .init()
    ) async throws -> (device: MatterDevice, node: MatterNode) {
        let device = try await home.device(endpoints: [endpoint], storage: storage)
        return (device, try await home.controller().commission(code: try code(), attestation: policy))
    }

    private func information(_ node: MatterNode) async throws -> Scenes.SceneInfo {
        try #require(try await node.read(Scenes.fabricSceneInfo, endpoint: 1).first)
    }

    private func add(
        _ id: UInt8, group: GroupID = 0, time: UInt32 = 0, name: String = "", _ states: [Scenes.ClusterState] = [],
        to node: MatterNode
    ) async throws -> InteractionStatus {
        try await node.invoke(
            Scenes.AddScene(
                groupID: group, sceneID: id, transitionTime: time, sceneName: name, extensionFieldSetStructs: states),
            endpoint: 1
        ).status
    }

    private static func state(_ cluster: ClusterID, _ values: Scenes.AttributeState...) -> Scenes.ClusterState {
        .init(clusterID: cluster, attributeValueList: values)
    }

    private static let dim = [
        state(OnOff.id, .init(attributeID: 0, valueUnsigned8: 1)),
        state(LevelControl.id, .init(attributeID: 0, valueUnsigned8: 20)),
    ]

    // MARK: Coming back

    @Test(arguments: [
        LightColor.temperature(mireds: 300), .xy(x: 20_000, y: 21_000), .hue(120, saturation: 200),
    ])
    func aLightIsAgainWhatItWas(color: LightColor) async throws {
        // Given
        let (device, node) = try await light()
        try await device.setColor(color, endpoint: 1)
        #expect(
            try await node.invoke(Scenes.StoreScene(groupID: 0, sceneID: 7), endpoint: 1).status == .success)
        #expect(try await information(node).sceneValid)

        // When
        try await node.invoke(LevelControl.MoveToLevelWithOnOff(level: 1), endpoint: 1)
        try await device.setColor(.temperature(mireds: 200), endpoint: 1)
        #expect(try await !information(node).sceneValid)
        try await node.invoke(Scenes.RecallScene(groupID: 0, sceneID: 7), endpoint: 1)

        // Then: a scene has no 8-bit hue, and holds the same color as x and y
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 200)
        let expected = color.mode == .hueAndSaturation ? color.converted(to: .xy) : color
        #expect(await device.color(endpoint: 1) == expected)
        let information = try await information(node)
        #expect(information.sceneValid && information.currentScene == 7 && information.sceneCount == 1)
    }

    @Test func aSceneMayTakeItsTime() async throws {
        // Given
        let (device, node) = try await light()
        #expect(try await add(1, time: 60_000, Self.dim, to: node) == .success)

        // When: the time of the command replaces the scene's
        try await node.invoke(Scenes.RecallScene(groupID: 0, sceneID: 1, transitionTime: .some(300)), endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) ?? 0 != 20)
        #expect(try await eventually { await device.value(of: LevelControl.currentLevel, endpoint: 1) == 20 })
        // The way there is part of the scene.
        #expect(try await information(node).sceneValid)
    }

    @Test func aLightThatGoesOffDimsFirst() async throws {
        // Given
        let (device, node) = try await light()
        let off = [
            Self.state(OnOff.id, .init(attributeID: 0, valueUnsigned8: 0)),
            Self.state(LevelControl.id, .init(attributeID: 0, valueUnsigned8: 20)),
        ]
        #expect(try await add(1, time: 300, off, to: node) == .success)

        // When
        try await node.invoke(Scenes.RecallScene(groupID: 0, sceneID: 1), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(try await eventually { await device.value(of: OnOff.onOff, endpoint: 1) == false })
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 20)
    }

    @Test func aLightOffWithAnEffectComesBack() async throws {
        // Given
        let (device, node) = try await light()

        // When
        try await node.invoke(OnOff.OffWithEffect(), endpoint: 1)
        try await device.set(LevelControl.currentLevel, to: 3, endpoint: 1)
        // The scene is that of the first time.
        try await node.invoke(OnOff.OffWithEffect(), endpoint: 1)
        try await node.invoke(OnOff.OnWithRecallGlobalScene(), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 200)
    }

    // MARK: The table

    @Test func aSceneIsKept() async throws {
        // Given
        let storage = InMemoryStorage()
        let (device, node) = try await light(storage: storage)
        #expect(try await add(1, time: 1500, name: "Evening", Self.dim, to: node) == .success)

        // When
        await device.stop()
        _ = try await home.device(endpoints: [.colorLight(id: 1)], storage: storage)

        // Then
        let scene = try await node.invoke(Scenes.ViewScene(groupID: 0, sceneID: 1), endpoint: 1)
        #expect(scene.status == .success)
        #expect(scene.sceneName == "Evening" && scene.transitionTime == 1500)
        #expect(scene.extensionFieldSetStructs?.map(\.tlv) == Self.dim.map(\.tlv))
    }

    @Test func aFabricHasHalfOfTheRoom() async throws {
        // Given
        let node = try await light().node
        #expect(try await node.read(Scenes.sceneTableSize, endpoint: 1) == 16)

        // When
        for id in 1...7 as ClosedRange<UInt8> { #expect(try await add(id, to: node) == .success) }

        // Then
        #expect(try await add(8, to: node) == .resourceExhausted)
        // One that exists can still change.
        #expect(try await add(7, name: "Other", to: node) == .success)
        let membership = try await node.invoke(Scenes.GetSceneMembership(groupID: 0), endpoint: 1)
        #expect(membership.sceneList == [1, 2, 3, 4, 5, 6, 7] && membership.capacity == 0)

        // When
        #expect(try await node.invoke(Scenes.RemoveScene(groupID: 0, sceneID: 2), endpoint: 1).status == .success)
        #expect(try await node.invoke(Scenes.RemoveScene(groupID: 0, sceneID: 2), endpoint: 1).status == .notFound)
        #expect(try await information(node).remainingCapacity == 1)
        #expect(try await node.invoke(Scenes.RemoveAllScenes(groupID: 0), endpoint: 1).status == .success)

        // Then
        #expect(try await information(node).sceneCount == 0)
    }

    @Test func aSceneIsCopied() async throws {
        // Given
        func copy(all: Bool = false, _ from: UInt8, to: UInt8) async throws -> InteractionStatus {
            try await node.invoke(
                Scenes.CopyScene(
                    copiesAll: all, groupIdentifierFrom: 0, sceneIdentifierFrom: from, groupIdentifierTo: 0,
                    sceneIdentifierTo: to), endpoint: 1
            ).status
        }
        let (device, node) = try await light()
        #expect(try await add(1, name: "Evening", Self.dim, to: node) == .success)

        // Then
        #expect(try await copy(1, to: 2) == .success)
        #expect(await device.scenes.map(\.key.id) == [1, 2])
        #expect(await device.scenes.map(\.name) == ["Evening", "Evening"])
        #expect(try await copy(9, to: 3) == .notFound)
        #expect(try await copy(1, to: 0xff) == .constraintError)
        #expect(try await copy(all: true, 0, to: 0) == .success)
        #expect(await device.scenes.count == 2)

        // When
        for id in 3...7 as ClosedRange<UInt8> { #expect(try await add(id, to: node) == .success) }

        // Then
        #expect(try await copy(1, to: 8) == .resourceExhausted)
        #expect(try await copy(1, to: 7) == .success)
    }

    @Test func whatIsWrongIsRefused() async throws {
        let node = try await light().node
        #expect(try await add(0xff, to: node) == .constraintError)
        #expect(try await add(1, time: 60_000_001, to: node) == .constraintError)
        #expect(try await add(1, name: "A name of 17 bytes", to: node) == .constraintError)
        // The light isn't in this group.
        #expect(try await add(1, group: 5, to: node) == .invalidCommand)
        for wrong in [
            // A scene doesn't hold a time, a level is an 8-bit number, and a value is one.
            Self.state(OnOff.id, .init(attributeID: 0x4001, valueUnsigned16: 1)),
            Self.state(LevelControl.id, .init(attributeID: 0, valueUnsigned16: 20)),
            Self.state(LevelControl.id, .init(attributeID: 0, valueUnsigned8: 20, valueUnsigned16: 20)),
            Self.state(LevelControl.id, .init(attributeID: 0)),
        ] {
            #expect(try await add(1, [wrong], to: node) == .invalidCommand)
        }
        #expect(
            await status { try await node.invoke(Scenes.RecallScene(groupID: 0, sceneID: 1), endpoint: 1) }
                == .notFound)
    }

    @Test func aValueTooHighIsBroughtDown() async throws {
        // Given
        let node = try await light().node
        let states = [
            Self.state(LevelControl.id, .init(attributeID: 0, valueUnsigned8: 255)),
            // A light has no lock.
            Self.state(0x0101, .init(attributeID: 0, valueUnsigned8: 1)),
        ]

        // When
        #expect(try await add(1, states, to: node) == .success)

        // Then
        let held = try await node.invoke(Scenes.ViewScene(groupID: 0, sceneID: 1), endpoint: 1)
            .extensionFieldSetStructs
        #expect(held?.map(\.clusterID) == [LevelControl.id])
        #expect(held?.first?.attributeValueList.first?.valueUnsigned8 == 254)
    }

    @Test func theScenesOfAGroupLeaveWithIt() async throws {
        // Given
        let device = try await home.device(endpoints: [.colorLight(id: 1, isOn: true, level: 200)])
        let controller = try await home.controller()
        let node = try await controller.commission(code: try code(), attestation: policy)
        let groups = try await MatterGroups(controller: controller, storage: InMemoryStorage())
        let group = try await groups.create(name: "Kitchen")
        try await groups.add(node, endpoint: 1, to: group)
        #expect(try await add(1, group: group.id, Self.dim, to: node) == .success)
        #expect(try await add(1, to: node) == .success)

        // When: one message for all the lights
        try await groups.invoke(Scenes.RecallScene(groupID: group.id, sceneID: 1), on: group)
        #expect(try await eventually { await device.value(of: LevelControl.currentLevel, endpoint: 1) == 20 })
        try await groups.remove(node, endpoint: 1, from: group)

        // Then
        #expect(await device.scenes.map(\.key.group) == [0])
        #expect(try await !information(node).sceneValid)

        // When
        try await node.remove()

        // Then
        #expect(await device.scenes.isEmpty)
    }

    // MARK: Effects

    @Test(
        arguments: [
            (Identify.Effect.blink, 1), (.breathe, 15), (.okay, 1), (.channelChange, 8), (.finish, 0), (.stop, 0),
            (.init(rawValue: 99), 1),
        ] as [(Identify.Effect, UInt16)])
    func anEffectLasts(effect: Identify.Effect, seconds: UInt16) async throws {
        let (device, node) = try await light()
        try await node.invoke(Identify.TriggerEffect(effect), endpoint: 1)
        #expect(await device.value(of: Identify.identifyTime, endpoint: 1) == .seconds(seconds))
    }

    @Test func anEffectEnds() async throws {
        let (device, node) = try await light()
        try await node.invoke(Identify.TriggerEffect(.breathe), endpoint: 1)
        try await node.invoke(Identify.TriggerEffect(.finish), endpoint: 1)
        #expect(await device.value(of: Identify.identifyTime, endpoint: 1) == .seconds(1))
        try await node.invoke(Identify.TriggerEffect(.stop), endpoint: 1)
        #expect(await device.value(of: Identify.identifyTime, endpoint: 1) == .zero)
    }
}
