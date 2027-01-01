import MatterTesting
import Testing

@testable import Matter

/// The lighting features of On/Off and Level Control.
@Suite(.serialized, .timeLimit(.minutes(1))) struct LightTests {
    private let home = Home()

    private func light(
        _ endpoint: DeviceEndpoint = .dimmableLight(id: 1, isOn: true), storage: InMemoryStorage = InMemoryStorage()
    ) async throws -> (device: MatterDevice, node: MatterNode) {
        let device = try await home.device(endpoints: [endpoint], storage: storage)
        let node = try await home.controller().commission(code: code(), attestation: policy)
        return (device, node)
    }

    @Test func aFadeGoesThroughTheLevels() async throws {
        // Given
        let (device, node) = try await light()
        var levels: [UInt8] = []
        let values = await device.values(of: LevelControl.currentLevel, endpoint: 1)

        // When
        try await node.invoke(LevelControl.MoveToLevel(level: 54, transitionTime: .seconds(1)), endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.remainingTime, endpoint: 1) ?? .zero > .zero)
        for await level in values {
            levels.append(level ?? 0)
            if level == 54 { break }
        }
        #expect(levels.count > 4)
        #expect(levels == levels.sorted(by: >))
        #expect(try await eventually { await device.value(of: LevelControl.remainingTime, endpoint: 1) == .zero })
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
    }

    @Test func aSubscriberHearsWhereAFadeStops() async throws {
        // Given
        let (device, node) = try await light()
        var heard = node.values(of: LevelControl.currentLevel, endpoint: 1).makeAsyncIterator()
        #expect(try await heard.next() == 254)

        // When
        try await node.invoke(LevelControl.Move(.down, rate: 100), endpoint: 1)
        #expect(
            try await eventually {
                (await device.value(of: LevelControl.currentLevel, endpoint: 1) ?? nil) ?? 254 < 240
            })
        try await node.invoke(LevelControl.Stop(), endpoint: 1)

        // Then
        let stopped = try #require(await device.value(of: LevelControl.currentLevel, endpoint: 1) ?? nil)
        #expect(stopped > 1)
        #expect(try await heard.next() == stopped)
        try await Task.sleep(for: .milliseconds(60))
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == stopped)
    }

    @Test func dimmingToTheLowestLevelTurnsOff() async throws {
        // Given
        let (device, node) = try await light(.dimmableLight(id: 1, isOn: true, level: 20))

        // When
        try await node.invoke(LevelControl.StepWithOnOff(.down, size: 200, transitionTime: .seconds(0.5)), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(try await eventually { await device.value(of: OnOff.onOff, endpoint: 1) == false })
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 1)
    }

    @Test func turningOffStopsAFade() async throws {
        // Given
        let (device, node) = try await light()
        try await node.invoke(LevelControl.MoveToLevel(level: 1, transitionTime: .seconds(10)), endpoint: 1)

        // When
        try await device.set(OnOff.onOff, to: false, endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.remainingTime, endpoint: 1) == .zero)
        let level = await device.value(of: LevelControl.currentLevel, endpoint: 1)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == level)
    }

    @Test func aLightThatIsOffKeepsItsLevelUnlessTheCommandInsists() async throws {
        // Given
        let (device, node) = try await light(.dimmableLight(id: 1, isOn: false, level: 100))

        // When
        try await node.invoke(LevelControl.MoveToLevel(level: 50), endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 100)

        // When
        let insisting = TLVValue.fields([0: .uint(50), 1: .null, 2: .uint(1), 3: .uint(1)])
        try await node.invoke(Raw(tlv: insisting), endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 50)
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == false)
    }

    @Test func aLightTurnsOnAtTheChosenLevel() async throws {
        // Given
        let (device, node) = try await light(.dimmableLight(id: 1, isOn: false, level: 100))
        try await node.write(LevelControl.onLevel, 30, endpoint: 1)

        // When
        try await node.invoke(OnOff.On(), endpoint: 1)

        // Then
        #expect(await device.value(of: LevelControl.currentLevel, endpoint: 1) == 30)
    }

    @Test func aTimedLightTurnsOffAndWaits() async throws {
        // Given
        let (device, node) = try await light(.onOffLight(id: 1))
        let command = OnOff.OnWithTimedOff(onTime: .seconds(0.3), offWaitTime: .seconds(20))

        // When
        try await node.invoke(command, endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(try await eventually { await device.value(of: OnOff.onOff, endpoint: 1) == false })
        // The time ended by itself: nobody has to wait.
        #expect(await device.value(of: OnOff.offWaitTime, endpoint: 1) == .zero)

        // When it is turned off before the end
        try await node.invoke(command, endpoint: 1)
        try await node.invoke(OnOff.Off(), endpoint: 1)
        try await node.invoke(command, endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == false)
        #expect(await device.value(of: OnOff.onTime, endpoint: 1) == .zero)
        #expect(await device.value(of: OnOff.offWaitTime, endpoint: 1) ?? .zero > .zero)
    }

    @Test(arguments: [(0, true, false), (1, false, true), (2, true, false), (2, false, true), (nil, true, true)])
    func aLightStartsAsChosen(choice: UInt8?, before: Bool, after: Bool) async throws {
        // Given
        let storage = InMemoryStorage()
        let endpoint = DeviceEndpoint.dimmableLight(id: 1, isOn: before, level: 100)
        let (device, node) = try await light(endpoint, storage: storage)
        try await node.write(OnOff.startUpOnOff, choice, endpoint: 1)
        try await node.write(LevelControl.startUpCurrentLevel, choice == nil ? nil : 0, endpoint: 1)
        await device.stop()

        // When
        let restarted = try await home.device(port: 5541, endpoints: [endpoint], storage: storage)

        // Then
        #expect(await restarted.value(of: OnOff.onOff, endpoint: 1) == after)
        #expect(await restarted.value(of: LevelControl.currentLevel, endpoint: 1) == (choice == nil ? 100 : 1))
    }

    @Test func impossibleValuesAreRefused() async throws {
        // Given
        let (_, node) = try await light()

        // Then
        #expect(await status { try await node.write(OnOff.startUpOnOff, 3, endpoint: 1) } == .constraintError)
        #expect(
            await status {
                try await node.invoke(OnOff.OnWithTimedOff(onTime: TenthsOfSecond(rawValue: 0xffff)), endpoint: 1)
            }
                == .constraintError)
        #expect(
            await status { try await node.invoke(LevelControl.MoveToLevel(level: 255), endpoint: 1) }
                == .constraintError)
        #expect(
            await status { try await node.invoke(LevelControl.Move(.up, rate: 0), endpoint: 1) } == .invalidCommand)
        #expect(
            await status { try await node.invoke(LevelControl.Step(.up, size: 0), endpoint: 1) } == .invalidCommand)
    }

    @Test func theSceneIsStoredOnce() async throws {
        // Given
        let (device, node) = try await light()

        // When
        try await node.invoke(OnOff.OffWithEffect(), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == false)
        #expect(await device.value(of: OnOff.globalSceneControl, endpoint: 1) == false)

        // When
        try await node.invoke(OnOff.OnWithRecallGlobalScene(), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        #expect(await device.value(of: OnOff.globalSceneControl, endpoint: 1) == true)
    }
}

/// MoveToLevel with fields of our choice.
private struct Raw: ClusterCommand {
    typealias Response = NoFields
    typealias Cluster = LevelControl
    static let id: CommandID = 0x00
    var tlv: TLVValue
}
