import MatterTesting
import Testing

@testable import Matter

@Suite struct LightColorTests {
    /// The primaries and the white of sRGB (IEC 61966-2-1), and the standard illuminant A (CIE 15), a body at 2856 K.
    @Test(
        arguments: [
            (.hue(0, saturation: 254), 0.64, 0.33), (.hue(85, saturation: 254), 0.30, 0.60),
            (.hue(169, saturation: 254), 0.15, 0.06), (.hue(0, saturation: 0), 0.3127, 0.3290),
            (.temperature(mireds: 350), 0.4476, 0.4074),
        ] as [(LightColor, Double, Double)])
    func colorsAreWhereTheStandardsPutThem(color: LightColor, x: Double, y: Double) throws {
        // When
        guard case .xy(let gotX, let gotY) = color.converted(to: .xy) else { throw TLVError.unexpectedValue }

        // Then
        #expect(abs(Double(gotX) / 65536 - x) < 0.006)
        #expect(abs(Double(gotY) / 65536 - y) < 0.006)
    }

    @Test(
        arguments: [
            .hue(40, saturation: 200), .hue(127, saturation: 100), .hue(230, saturation: 254),
            .temperature(mireds: 153),
            .temperature(mireds: 300), .temperature(mireds: 480),
        ] as [LightColor])
    func aColorComesBackFromAPoint(color: LightColor) {
        // When
        let back = color.converted(to: .xy).converted(to: color.mode)

        // Then
        switch (color, back) {
        case (.hue(let hue, let saturation), .hue(let gotHue, let gotSaturation)):
            #expect(abs(Int(hue) - Int(gotHue)) <= 1)
            #expect(abs(Int(saturation) - Int(gotSaturation)) <= 1)
        case (.temperature(let mireds), .temperature(let got)): #expect(abs(Int(mireds) - Int(got)) <= 6)
        default: Issue.record("another form: \(back)")
        }
    }

    @Test func noColorTraps() {
        for value in [0, 1, 0x2f91, 0x54fe, 0x8000, 0xfeff, 0xffff] as [UInt16] {
            for other in [0, 1, 0x2f91, 0x54fe, 0x8000, 0xfeff, 0xffff] as [UInt16] {
                let byte = UInt8(truncatingIfNeeded: value)
                for color in [
                    .xy(x: value, y: other), .temperature(mireds: value), .hue(byte, saturation: UInt8(other >> 8)),
                ] as [LightColor] {
                    for mode in [.hueAndSaturation, .xy, .temperature] as [ColorControl.Mode] {
                        #expect(color.converted(to: mode).mode == mode)
                    }
                }
            }
        }
    }

    @Test(
        arguments: [
            (10, 100, .shortest, 90), (10, 100, .longest, -166), (10, 200, .shortest, -66), (10, 200, .longest, 190),
            (10, 100, .up, 90), (10, 100, .down, -166), (100, 10, .up, 166), (100, 10, .down, -90),
            (10, 138, .shortest, 128), (10, 138, .longest, 128), (10, 10, .down, 0),
        ] as [(Int, Int, ColorControl.HueDirection, Int)])
    func aHueGoesTheWayAsked(from: Int, to: Int, direction: ColorControl.HueDirection, distance: Int) {
        // Given
        let change = ColorMovement.Change.hue(.toHue(to, direction, .seconds(1)))

        // Then
        #expect(change.way(from: from).distance == distance)
    }
}

@Suite struct FadeTests {
    @Test func aFadeIsNeverLate() {
        // Given: ten steps of a second, the last of which starts late
        let start = ContinuousClock.now
        let axis = Fade.Axis(attribute: AttributePath(), from: 10, distance: -10, start: start, duration: .seconds(10))

        // Then
        #expect(axis.pause(at: start) == .seconds(1))
        #expect(axis.pause(at: start + .milliseconds(9300)) == .milliseconds(700))
        #expect(axis.value(at: start + .seconds(10)) == 0)
    }
}

/// Color Control.
@Suite(.serialized, .timeLimit(.minutes(1))) struct ColorTests {
    private let home = Home()

    private func light(
        _ endpoint: DeviceEndpoint = .colorLight(id: 1, isOn: true), storage: InMemoryStorage = InMemoryStorage()
    ) async throws -> (device: MatterDevice, node: MatterNode) {
        let device = try await home.device(endpoints: [endpoint], storage: storage)
        let node = try await home.controller().commission(code: code(), attestation: policy)
        return (device, node)
    }

    @Test func aFadeGoesThroughTheColors() async throws {
        // Given
        let (device, node) = try await light(
            .colorLight(id: 1, isOn: true, color: .xy(x: 10_000, y: 20_000)))
        let colors = await device.colors(endpoint: 1)

        // When
        try await node.invoke(ColorControl.MoveToColor(x: 30_000, y: 10_000, transitionTime: .seconds(1)), endpoint: 1)

        // Then
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1) ?? .zero > .zero)
        var count = 0
        for await color in colors {
            count += 1
            guard case .xy(let x, let y) = color else { throw TLVError.unexpectedValue }
            // Both coordinates of a color are of the same moment.
            #expect(abs((Int(x) - 10_000) - 2 * (20_000 - Int(y))) <= 2)
            if color == .xy(x: 30_000, y: 10_000) { break }
        }
        #expect(count > 4)
        #expect(try await eventually { await device.value(of: ColorControl.remainingTime, endpoint: 1) == .zero })
    }

    @Test func theHueAndTheSaturationChangeOnTheirOwn() async throws {
        // Given
        let (device, node) = try await light(.colorLight(id: 1, isOn: true, color: .hue(0, saturation: 0)))

        // When
        try await node.invoke(ColorControl.MoveHue(.up, rate: 100), endpoint: 1)
        try await node.invoke(
            ColorControl.MoveToSaturation(saturation: 200, transitionTime: .seconds(0.3)), endpoint: 1)

        // Then
        #expect(
            try await eventually { await device.value(of: ColorControl.currentSaturation, endpoint: 1) == 200 })
        let hue = await device.value(of: ColorControl.currentHue, endpoint: 1)
        #expect(try await eventually { await device.value(of: ColorControl.currentHue, endpoint: 1) != hue })
        // A hue that moves has no end.
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1)?.rawValue == 0xfffe)

        // When
        try await node.invoke(ColorControl.MoveHue(.stop), endpoint: 1)

        // Then
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1) == .zero)
        let stopped = await device.color(endpoint: 1)
        try await Task.sleep(for: .milliseconds(60))
        #expect(await device.color(endpoint: 1) == stopped)
    }

    @Test func aHueGoesAround() async throws {
        // Given
        let (device, node) = try await light(.colorLight(id: 1, isOn: true, color: .hue(250, saturation: 254)))

        // When
        try await node.invoke(ColorControl.StepHue(.up, size: 20), endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .hue(14, saturation: 254))

        // When
        try await node.invoke(ColorControl.StepHue(.down, size: 20), endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .hue(250, saturation: 254))
    }

    @Test func stoppingOneFormLeavesAnotherGoing() async throws {
        // Given
        let (device, node) = try await light()
        try await node.invoke(ColorControl.MoveColorTemperature(.up, rate: 10), endpoint: 1)

        // When
        try await node.invoke(ColorControl.MoveHue(.stop), endpoint: 1)

        // Then
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1) ?? .zero > .zero)

        // When
        try await node.invoke(ColorControl.StopMoveStep(), endpoint: 1)

        // Then
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1) == .zero)
    }

    @Test func anotherFormStartsFromTheSameColor() async throws {
        // Given
        let (device, node) = try await light(.colorLight(id: 1, isOn: true, color: .hue(0, saturation: 254)))

        // When
        try await node.invoke(ColorControl.StepColor(x: -100, y: 0), endpoint: 1)

        // Then: red, near (0.64, 0.33)
        guard case .xy(let x, let y) = await device.color(endpoint: 1) else { throw TLVError.unexpectedValue }
        #expect(abs(Int(x) - 41_843) < 100)
        #expect(abs(Int(y) - 21_627) < 100)
        #expect(try await node.read(ColorControl.colorMode, endpoint: 1) == .xy)
        #expect(try await node.read(ColorControl.enhancedColorMode, endpoint: 1) == .xy)
    }

    @Test func aWhiteStaysWithinTheLimits() async throws {
        // Given
        let (device, node) = try await light(
            .colorTemperatureLight(id: 1, isOn: true, mireds: 300, range: 200...400))

        // When
        try await node.invoke(ColorControl.MoveToColorTemperature(mireds: 1000), endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .temperature(mireds: 400))

        // When
        try await node.invoke(ColorControl.StepColorTemperature(.down, size: 300, minimum: 250), endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .temperature(mireds: 250))

        // When
        try await node.invoke(ColorControl.MoveColorTemperature(.down, rate: 1000), endpoint: 1)

        // Then
        #expect(try await eventually { await device.color(endpoint: 1) == .temperature(mireds: 200) })
    }

    @Test func aWhiteLightHasNoOtherColor() async throws {
        // Given
        let (device, node) = try await light(.colorTemperatureLight(id: 1, isOn: true))

        // Then
        #expect(
            await status { try await node.invoke(ColorControl.MoveToHue(hue: 1), endpoint: 1) } == .unsupportedCommand)
        await #expect(throws: InteractionStatus.unsupportedAttribute) {
            try await device.setColor(.hue(0, saturation: 0), endpoint: 1)
        }
    }

    @Test func aLightThatIsOffKeepsItsColorUnlessToldOtherwise() async throws {
        // Given
        let (device, node) = try await light(.colorLight(id: 1, isOn: false))
        let command = ColorControl.MoveToColorTemperature(mireds: 400)

        // When
        try await node.invoke(command, endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .temperature(mireds: 250))

        // When
        try await node.write(ColorControl.options, 1, endpoint: 1)
        try await node.invoke(command, endpoint: 1)

        // Then
        #expect(await device.color(endpoint: 1) == .temperature(mireds: 400))
    }

    @Test(arguments: [(0, 300), (1, 300), (2, 500)] as [(UInt8, UInt16)])
    func aWhiteFollowsTheBrightnessWhenAsked(options: UInt8, mireds: UInt16) async throws {
        // Given
        let (device, node) = try await light(.colorTemperatureLight(id: 1, isOn: true, mireds: 300))
        try await node.write(LevelControl.options, options, endpoint: 1)

        // When
        try await node.invoke(LevelControl.MoveToLevel(level: 1, transitionTime: .seconds(0.2)), endpoint: 1)

        // Then
        #expect(try await eventually { await device.value(of: LevelControl.currentLevel, endpoint: 1) == 1 })
        #expect(await device.color(endpoint: 1) == .temperature(mireds: mireds))
    }

    @Test func theAppChangesTheColor() async throws {
        // Given
        let (device, node) = try await light()
        var heard = node.values(of: ColorControl.currentHue, endpoint: 1).makeAsyncIterator()
        _ = try await heard.next()
        try await node.invoke(ColorControl.MoveColorTemperature(.up, rate: 10), endpoint: 1)

        // When
        try await device.setColor(.hue(170, saturation: 255), endpoint: 1)

        // Then
        #expect(try await heard.next() == 170)
        #expect(await device.color(endpoint: 1) == .hue(170, saturation: 254))
        #expect(await device.value(of: ColorControl.remainingTime, endpoint: 1) == .zero)
    }

    @Test(
        arguments: [
            (nil, .hue(9, saturation: 90)), (370, .temperature(mireds: 370)), (1000, .hue(9, saturation: 90)),
        ] as [(UInt16?, LightColor)])
    func aLightStartsAsChosen(choice: UInt16?, color: LightColor) async throws {
        // Given
        let storage = InMemoryStorage()
        let (device, node) = try await light(storage: storage)
        try await node.invoke(ColorControl.MoveToHueAndSaturation(hue: 9, saturation: 90), endpoint: 1)
        try await node.write(ColorControl.startUpColorTemperatureMireds, choice, endpoint: 1)
        await device.stop()

        // When
        let restarted = try await home.device(port: 5541, endpoints: [.colorLight(id: 1)], storage: storage)

        // Then
        #expect(await restarted.color(endpoint: 1) == color)
    }

    @Test func impossibleValuesAreRefused() async throws {
        // Given
        let (device, node) = try await light()
        func answer(_ command: some ClusterCommand) async -> InteractionStatus? {
            await status { _ = try await node.invoke(command, endpoint: 1) }
        }

        // Then
        #expect(await answer(ColorControl.MoveToHue(hue: 255)) == .constraintError)
        #expect(
            await answer(ColorControl.MoveToHue(hue: 1, transitionTime: TenthsOfSecond(rawValue: 0xffff)))
                == .constraintError)
        #expect(await answer(ColorControl.MoveToSaturation(saturation: 255)) == .constraintError)
        #expect(await answer(ColorControl.MoveToColor(x: 0xff00, y: 0)) == .constraintError)
        #expect(await answer(ColorControl.MoveToColorTemperature(mireds: 0xff00)) == .constraintError)
        #expect(
            await answer(ColorControl.MoveColorTemperature(.up, rate: 1, minimum: 300, maximum: 200))
                == .constraintError)
        #expect(await answer(ColorControl.MoveHue(.up, rate: 0)) == .invalidCommand)
        #expect(await answer(ColorControl.StepSaturation(.up, size: 0)) == .invalidCommand)
        #expect(await answer(ColorControl.StepColor(x: 0, y: 0)) == .invalidCommand)
        #expect(
            await status { try await node.write(ColorControl.startUpColorTemperatureMireds, 0, endpoint: 1) }
                == .constraintError)
        #expect(await device.color(endpoint: 1) == .temperature(mireds: 250))
    }
}
