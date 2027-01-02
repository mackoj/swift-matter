/// A change of brightness or color under way.
struct Fade {
    /// One of the values that change.
    struct Axis {
        var attribute: AttributePath
        var from: Int
        var distance: Int
        var start: ContinuousClock.Instant
        var duration: Duration
        /// The distance is covered again and again.
        var isEndless = false

        var end: ContinuousClock.Instant { start + duration }

        /// The time for one unit, but no more than 50 a second, and never past the end.
        func pause(at now: ContinuousClock.Instant) -> Duration {
            let pause = max(duration / abs(distance), .milliseconds(20))
            return isEndless ? pause : min(pause, end - now)
        }

        func value(at now: ContinuousClock.Instant) -> Int {
            guard isEndless || now < end else { return from + distance }
            return from + Int(Double(distance) * ((now - start) / duration))
        }
    }

    var endpoint: EndpointID
    var axes: [Axis]
    /// The light goes off at the lowest level.
    var turnsOff = false
    /// When the subscribers last heard of the values.
    var lastReport = ContinuousClock.now
    var task: Task<Void, Never>?
}

/// What the commands of On/Off, Level Control and Color Control have in common.
extension MatterDevice {
    private static let lowestLevel: UInt8 = 1
    private static let highestLevel: UInt8 = 254

    /// Changes an attribute that the endpoint may not have: a cluster of the app's own can have the number of On/Off.
    private func setLight<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, to value: Value, endpoint: EndpointID, isReported: Bool = true
    ) {
        setLight(AttributePath(attribute, endpoint: endpoint), to: value.tlv, isReported: isReported)
    }

    private func setLight(_ path: AttributePath, to value: TLVValue, isReported: Bool = true) {
        guard values[path] != nil else { return }
        setValue(value, at: path, isReported: isReported)
    }

    /// The color follows if it has to.
    private func setLevel(_ level: UInt8, endpoint: EndpointID) {
        setLight(LevelControl.currentLevel, to: level, endpoint: endpoint)
        followLevel(endpoint)
    }

    private func isOn(_ endpoint: EndpointID) -> Bool { value(of: OnOff.onOff, endpoint: endpoint) ?? true }

    /// What a light does after a power cut, if a client chose it.
    func applyStartUp() {
        for endpoint in endpoints.keys {
            if let choice = value(of: OnOff.startUpOnOff, endpoint: endpoint) ?? nil {
                setLight(OnOff.onOff, to: choice == 2 ? !isOn(endpoint) : choice == 1, endpoint: endpoint)
            }
            if let level = value(of: LevelControl.startUpCurrentLevel, endpoint: endpoint) ?? nil {
                // Zero stands for the lowest.
                setLight(LevelControl.currentLevel, to: max(level, Self.lowestLevel), endpoint: endpoint)
            }
            if let mireds = value(of: ColorControl.startUpColorTemperatureMireds, endpoint: endpoint) ?? nil,
                temperatures(of: endpoint).contains(Int(mireds))
            {
                write(.temperature(mireds: mireds), endpoint: endpoint)
            }
        }
    }

    /// Ends what is under way on the lights.
    func stopLights() {
        for path in fades.keys { stopFade(path) }
        for timer in lightTimers.values { timer.cancel() }
        lightTimers = [:]
    }

    // MARK: On and off

    /// - Parameter movesLevel: whether the brightness follows, as it does unless a change of brightness is the cause.
    func switchLight(_ isOn: Bool, endpoint: EndpointID, movesLevel: Bool = true) {
        let wasOn = value(of: OnOff.onOff, endpoint: endpoint)
        setLight(OnOff.onOff, to: isOn, endpoint: endpoint)
        if isOn {
            setLight(OnOff.globalSceneControl, to: true, endpoint: endpoint)
            if value(of: OnOff.onTime, endpoint: endpoint) == .zero {
                setLight(OnOff.offWaitTime, to: .zero, endpoint: endpoint)
            }
        } else {
            setLight(OnOff.onTime, to: .zero, endpoint: endpoint)
        }
        updateLightTimer(endpoint)
        guard movesLevel, wasOn != isOn else { return }
        stopFade(AttributePath(LevelControl.remainingTime, endpoint: endpoint))
        // Without `OnLevel`, a light comes back as bright as it was.
        if let onLevel = value(of: LevelControl.onLevel, endpoint: endpoint) ?? nil {
            setLevel(isOn ? onLevel : Self.lowestLevel, endpoint: endpoint)
        }
    }

    /// Turns the light on for a while. After that, and for another while, the same command does not turn it on again.
    func turnOn(_ command: OnOff.OnWithTimedOff, endpoint: EndpointID) {
        let isOn = isOn(endpoint)
        if command.onlyWhenOn, !isOn { return }
        if !isOn { leaveScene(endpoint) }
        let wait = value(of: OnOff.offWaitTime, endpoint: endpoint) ?? .zero
        if !isOn, wait > .zero {
            setLight(OnOff.offWaitTime, to: min(wait, command.offWaitTime), endpoint: endpoint)
        } else {
            if !isOn { switchLight(true, endpoint: endpoint) }
            let left = value(of: OnOff.onTime, endpoint: endpoint) ?? .zero
            setLight(OnOff.onTime, to: max(left, command.onTime), endpoint: endpoint)
            setLight(OnOff.offWaitTime, to: command.offWaitTime, endpoint: endpoint)
        }
        updateLightTimer(endpoint)
    }

    /// The time that runs now: `OnTime` while the light is on, `OffWaitTime` while it is off. 0xffff never ends.
    private func runningTime(_ endpoint: EndpointID) -> (attribute: OnOff.Attribute<TenthsOfSecond>, left: UInt16)? {
        let attribute = isOn(endpoint) ? OnOff.onTime : OnOff.offWaitTime
        guard let left = value(of: attribute, endpoint: endpoint)?.rawValue, left > 0, left < 0xffff else { return nil }
        return (attribute, left)
    }

    /// Counts in tenths of a second, from now.
    func updateLightTimer(_ endpoint: EndpointID) {
        lightTimers.removeValue(forKey: endpoint)?.cancel()
        guard runningTime(endpoint) != nil else { return }
        lightTimers[endpoint] = Task { [weak self] in
            var next = ContinuousClock.now
            repeat {
                next += .milliseconds(100)
                do { try await Task.sleep(until: next, clock: .continuous) } catch { return }
            } while await self?.countDown(endpoint) == true
        }
    }

    /// Returns whether there is more to count.
    private func countDown(_ endpoint: EndpointID) async -> Bool {
        guard !Task.isCancelled, let (attribute, left) = runningTime(endpoint) else { return false }
        // Subscribers can count too: they hear of the start and of the end.
        setLight(attribute, to: TenthsOfSecond(rawValue: left - 1), endpoint: endpoint, isReported: left == 1)
        guard left == 1 else { return true }
        if attribute == OnOff.onTime {
            setLight(OnOff.offWaitTime, to: .zero, endpoint: endpoint)
            leaveScene(endpoint)
            switchLight(false, endpoint: endpoint)
            try? await save()
        }
        return false
    }

    // MARK: Brightness

    /// One of the commands that change the brightness.
    struct LevelMovement {
        enum Target {
            case level(UInt8)
            case step(Int)
        }

        var target: Target
        /// Levels a second, or `nil` to go by the duration.
        var rate: UInt8?
        var duration = Duration.zero
        /// It turns the light on, unless it dims it, and off at the lowest level.
        var changesOnOff: Bool
        var options: OptionsChange
    }

    /// Whether a command that leaves the light on or off has an effect.
    private func accepts<C: Cluster>(
        _ change: OptionsChange, _ options: Attribute<C, UInt8>, endpoint: EndpointID
    ) -> Bool {
        isOn(endpoint) || change.applied(to: value(of: options, endpoint: endpoint) ?? 0) & 1 != 0
    }

    func moveLevel(_ movement: LevelMovement, endpoint: EndpointID) {
        guard movement.changesOnOff || accepts(movement.options, LevelControl.options, endpoint: endpoint) else {
            return
        }
        leaveScene(endpoint)
        stopFade(AttributePath(LevelControl.remainingTime, endpoint: endpoint))
        let current = value(of: LevelControl.currentLevel, endpoint: endpoint) ?? nil
        let target: UInt8
        let brightens: Bool
        switch movement.target {
        case .level(let level):
            target = min(max(level, Self.lowestLevel), Self.highestLevel)
            brightens = target > Self.lowestLevel
        case .step(let size):
            let level = Int(current ?? Self.lowestLevel) + size
            target = UInt8(min(max(level, Int(Self.lowestLevel)), Int(Self.highestLevel)))
            brightens = size > 0
        }
        if movement.changesOnOff, brightens { switchLight(true, endpoint: endpoint, movesLevel: false) }

        let distance = Int(target) - Int(current ?? target)
        let duration = movement.rate.map { .seconds(abs(distance)) / Int($0) } ?? movement.duration
        let turnsOff = movement.changesOnOff && target == Self.lowestLevel
        guard let current, distance != 0, duration > .zero else {
            setLevel(target, endpoint: endpoint)
            if turnsOff { switchLight(false, endpoint: endpoint, movesLevel: false) }
            return
        }
        let axis = Fade.Axis(
            attribute: AttributePath(LevelControl.currentLevel, endpoint: endpoint), from: Int(current),
            distance: distance, start: .now, duration: duration)
        startFade(
            Fade(endpoint: endpoint, axes: [axis], turnsOff: turnsOff),
            at: AttributePath(LevelControl.remainingTime, endpoint: endpoint))
    }

    /// The command Stop.
    func stopLevel(_ options: OptionsChange, changesOnOff: Bool, endpoint: EndpointID) {
        if changesOnOff || accepts(options, LevelControl.options, endpoint: endpoint) {
            stopFade(AttributePath(LevelControl.remainingTime, endpoint: endpoint))
        }
    }

    // MARK: Fades

    /// - Parameter path: the remaining time of the cluster that the fade belongs to.
    private func startFade(_ fade: Fade, at path: AttributePath) {
        fades[path] = fade
        let pause = fade.axes.map { $0.pause(at: .now) }.min()
        fades[path]?.task = Task { [weak self] in
            var pause = pause
            while let next = pause {
                do { try await Task.sleep(for: next) } catch { return }
                pause = await self?.advanceFade(path)
            }
        }
        let time = remainingTime(of: fade)
        setRemainingTime(time, at: path, isReported: time > .seconds(1))
    }

    /// Ends the fade that changes an attribute, if any.
    func stopFade(of attribute: AttributePath) {
        for (path, fade) in fades where fade.axes.contains(where: { $0.attribute == attribute }) { stopFade(path) }
    }

    /// Leaves the light as it is now.
    func stopFade(_ path: AttributePath) {
        guard let fade = fades.removeValue(forKey: path) else { return }
        fade.task?.cancel()
        setRemainingTime(.zero, at: path, isReported: true)
        // The last values may not have been reported.
        for axis in fade.axes { markChanged(axis.attribute) }
        if path.cluster == LevelControl.id { followLevel(fade.endpoint) }
    }

    /// Returns the time until the next step, or `nil` at the end.
    private func advanceFade(_ path: AttributePath) async -> Duration? {
        guard !Task.isCancelled, let fade = fades[path] else { return nil }
        let now = ContinuousClock.now
        // At most one report a second: the values have the quality "quieter reporting".
        let isReported = now - fade.lastReport >= .seconds(1)
        if isReported { fades[path]?.lastReport = now }
        for axis in fade.axes { setAxis(axis, to: axis.value(at: now), isReported: isReported) }
        if path.cluster == LevelControl.id { followLevel(fade.endpoint, isReported: isReported) }
        announceColors()

        let moving = fade.axes.filter { $0.isEndless || now < $0.end }
        guard let pause = moving.map({ $0.pause(at: now) }).min() else {
            stopFade(path)
            if fade.turnsOff { switchLight(false, endpoint: fade.endpoint, movesLevel: false) }
            // The values in between are not worth a write to the storage.
            try? await save()
            return nil
        }
        if moving.count < fade.axes.count {
            for axis in fade.axes where now >= axis.end && !axis.isEndless { markChanged(axis.attribute) }
            fades[path]?.axes = moving
        }
        setRemainingTime(remainingTime(of: fade), at: path, isReported: false)
        return pause
    }

    private func setAxis(_ axis: Fade.Axis, to value: Int, isReported: Bool = true) {
        let isHue = axis.attribute == AttributePath(ColorControl.currentHue, endpoint: axis.attribute.endpoint)
        // Hues go around. As in the SDK, the circle has 256 of them, the last two being the same.
        setLight(axis.attribute, to: .uint(UInt64(isHue ? min(value & 0xff, 254) : value)), isReported: isReported)
    }

    private func remainingTime(of fade: Fade) -> Duration {
        let now = ContinuousClock.now
        return fade.axes.map { $0.isEndless ? .seconds(6554) : $0.end - now }.max() ?? .zero
    }

    /// In tenths of a second, rounded up.
    private func setRemainingTime(_ time: Duration, at path: AttributePath, isReported: Bool) {
        let tenths = (max(time, .zero) / .milliseconds(100)).rounded(.up)
        setLight(path, to: UInt16(min(tenths, 65_534)).tlv, isReported: isReported)
    }
}

// MARK: Color

/// What a command does to the color.
enum ColorMovement {
    struct Change {
        enum Kind {
            case to(Int, Duration)
            case toHue(Int, ColorControl.HueDirection, Duration)
            case by(Int, Duration)
            /// So many a second, until the end of the range. Hues have no end.
            case at(Int)
        }

        var attribute: AttributeID
        var range: ClosedRange<Int>
        var kind: Kind

        static func hue(_ kind: Kind) -> Change {
            Change(attribute: ColorControl.currentHue.id, range: 0...254, kind: kind)
        }
        static func saturation(_ kind: Kind) -> Change {
            Change(attribute: ColorControl.currentSaturation.id, range: 0...254, kind: kind)
        }
        static func x(_ kind: Kind) -> Change {
            Change(attribute: ColorControl.currentX.id, range: 0...0xfeff, kind: kind)
        }
        static func y(_ kind: Kind) -> Change {
            Change(attribute: ColorControl.currentY.id, range: 0...0xfeff, kind: kind)
        }
        /// - Parameter range: narrowed to what the light can do.
        static func temperature(_ kind: Kind, in range: ClosedRange<Int> = 0...0xfeff) -> Change {
            Change(attribute: ColorControl.colorTemperatureMireds.id, range: range, kind: kind)
        }

        /// The way from the current value, and the time it takes.
        func way(from current: Int) -> (distance: Int, duration: Duration, isEndless: Bool) {
            let isHue = attribute == ColorControl.currentHue.id
            func clamped(_ value: Int) -> Int { min(max(value, range.lowerBound), range.upperBound) - current }
            switch kind {
            case .to(let target, let duration): return (clamped(target), duration, false)
            case .by(let step, let duration): return (isHue ? step : clamped(current + step), duration, false)
            case .at(let rate):
                if isHue { return (rate, .seconds(1), true) }
                guard rate != 0 else { return (0, .zero, false) }
                let distance = clamped(rate > 0 ? range.upperBound : range.lowerBound)
                return (distance, .seconds(abs(distance)) / abs(rate), false)
            case .toHue(let target, let direction, let duration):
                let up = (target - current) & 0xff
                // Half a circle is as long both ways: up, as in the SDK.
                let goesUp =
                    switch direction {
                    case .shortest: up <= 128
                    case .longest: up >= 128
                    case .up: true
                    case .down: false
                    }
                return (goesUp || up == 0 ? up : up - 256, duration, false)
            }
        }
    }

    case change(ColorControl.Mode, [Change])
    /// Stops the changes of one form of color, or all of them.
    case stop(ColorControl.Mode?)
}

struct ColorObserver {
    var endpoint: EndpointID
    var last: LightColor
    var continuation: AsyncStream<LightColor>.Continuation
}

extension MatterDevice {
    /// The color of a light, in the form it was last given, or `nil` when the endpoint has none.
    public func color(endpoint: EndpointID) -> LightColor? {
        func value(_ attribute: ColorControl.Attribute<UInt16>) -> UInt16? {
            self.value(of: attribute, endpoint: endpoint)
        }
        switch self.value(of: ColorControl.colorMode, endpoint: endpoint) {
        case .xy:
            guard let x = value(ColorControl.currentX), let y = value(ColorControl.currentY) else { return nil }
            return .xy(x: x, y: y)
        case .temperature: return value(ColorControl.colorTemperatureMireds).map { .temperature(mireds: $0) }
        case .hueAndSaturation, .enhancedHueAndSaturation:
            guard let hue = self.value(of: ColorControl.currentHue, endpoint: endpoint),
                let saturation = self.value(of: ColorControl.currentSaturation, endpoint: endpoint)
            else { return nil }
            return .hue(hue, saturation: saturation)
        case nil: return nil
        }
    }

    /// The colors of a light: the present one, then each new one, up to 50 a second during a fade.
    ///
    /// The stream ends when the device stops, and at once when the endpoint has no color.
    public func colors(endpoint: EndpointID) -> AsyncStream<LightColor> {
        let (stream, continuation) = AsyncStream.makeStream(of: LightColor.self)
        guard let color = color(endpoint: endpoint) else {
            continuation.finish()
            return stream
        }
        let id = nextObserver
        nextObserver += 1
        colorObservers[id] = ColorObserver(endpoint: endpoint, last: color, continuation: continuation)
        // It holds the device for as long as someone listens.
        continuation.onTermination = { _ in Task { await self.removeColorObserver(id) } }
        continuation.yield(color)
        return stream
    }

    private func removeColorObserver(_ id: Int) { colorObservers[id] = nil }

    /// Changes the color of a light, and tells the subscribers. Throws when the endpoint has no color of this form.
    ///
    /// A white that the light can't make becomes the nearest one it can.
    public func setColor(_ color: LightColor, endpoint: EndpointID) async throws {
        try checkIsRunning()
        let attribute =
            switch color {
            case .hue: ColorControl.currentHue.id
            case .xy: ColorControl.currentX.id
            case .temperature: ColorControl.colorTemperatureMireds.id
            }
        guard values[AttributePath(endpoint: endpoint, cluster: ColorControl.id, attribute: attribute)] != nil else {
            throw InteractionStatus.unsupportedAttribute
        }
        leaveScene(endpoint)
        stopFade(AttributePath(ColorControl.remainingTime, endpoint: endpoint))
        write(color, endpoint: endpoint)
        announceColors()
        try await save()
    }

    /// Tells the app of the colors that changed, once all the attributes of each have.
    func announceColors() {
        for (id, observer) in colorObservers {
            guard let color = color(endpoint: observer.endpoint), color != observer.last else { continue }
            colorObservers[id]?.last = color
            observer.continuation.yield(color)
        }
    }

    private func write(_ color: LightColor, endpoint: EndpointID) {
        switch color {
        case .hue(let hue, let saturation):
            setLight(ColorControl.currentHue, to: min(hue, 254), endpoint: endpoint)
            setLight(ColorControl.currentSaturation, to: min(saturation, 254), endpoint: endpoint)
        case .xy(let x, let y):
            setLight(ColorControl.currentX, to: min(x, 0xfeff), endpoint: endpoint)
            setLight(ColorControl.currentY, to: min(y, 0xfeff), endpoint: endpoint)
        case .temperature(let mireds):
            let range = temperatures(of: endpoint)
            let mireds = min(max(Int(mireds), range.lowerBound), range.upperBound)
            setLight(ColorControl.colorTemperatureMireds, to: UInt16(mireds), endpoint: endpoint)
        }
        setLight(ColorControl.colorMode, to: color.mode, endpoint: endpoint)
        setLight(ColorControl.enhancedColorMode, to: color.mode, endpoint: endpoint)
    }

    /// The whites that the light can make, in mireds.
    private func temperatures(of endpoint: EndpointID) -> ClosedRange<Int> {
        guard let coldest = value(of: ColorControl.colorTempPhysicalMinMireds, endpoint: endpoint),
            let warmest = value(of: ColorControl.colorTempPhysicalMaxMireds, endpoint: endpoint), coldest <= warmest
        else { return 1...0xfeff }
        return Int(coldest)...Int(warmest)
    }

    func moveColor(_ movement: ColorMovement, options: OptionsChange, endpoint: EndpointID) {
        guard accepts(options, ColorControl.options, endpoint: endpoint), let color = color(endpoint: endpoint) else {
            return
        }
        leaveScene(endpoint)
        let path = AttributePath(ColorControl.remainingTime, endpoint: endpoint)
        guard case .change(let mode, let changes) = movement else {
            if case .stop(let mode) = movement, mode == nil || mode == color.mode { stopFade(path) }
            return
        }
        // The hue and the saturation change on their own: a command for one leaves the other going.
        var axes = color.mode == mode ? fades[path]?.axes ?? [] : []
        axes.removeAll { axis in changes.contains { $0.attribute == axis.attribute.attribute } }
        stopFade(path)
        if color.mode != mode { write(color.converted(to: mode), endpoint: endpoint) }
        for var change in changes {
            let attribute = AttributePath(endpoint: endpoint, cluster: ColorControl.id, attribute: change.attribute)
            guard let current: UInt16 = try? values[attribute]?.unsigned() else { continue }
            if change.attribute == ColorControl.colorTemperatureMireds.id {
                change.range = change.range.clamped(to: temperatures(of: endpoint))
            }
            let way = change.way(from: Int(current))
            let axis = Fade.Axis(
                attribute: attribute, from: Int(current), distance: way.distance, start: .now, duration: way.duration,
                isEndless: way.isEndless)
            if way.distance == 0 || way.duration <= .zero {
                setAxis(axis, to: axis.from + axis.distance)
            } else {
                axes.append(axis)
            }
        }
        if !axes.isEmpty { startFade(Fade(endpoint: endpoint, axes: axes), at: path) }
        announceColors()
    }

    /// Makes the white warmer as the light dims, like a light bulb, if a client asked for it in Level Control's options.
    ///
    /// How much is up to the device. This is what the SDK does.
    func followLevel(_ endpoint: EndpointID, isReported: Bool = true) {
        guard (value(of: LevelControl.options, endpoint: endpoint) ?? 0) & 2 != 0,
            value(of: ColorControl.colorMode, endpoint: endpoint) == .temperature,
            let level = value(of: LevelControl.currentLevel, endpoint: endpoint) ?? nil,
            let coldest = value(of: ColorControl.coupleColorTempToLevelMinMireds, endpoint: endpoint)
        else { return }
        let warmest = temperatures(of: endpoint).upperBound
        let mireds =
            switch level {
            case ...Self.lowestLevel: warmest
            case Self.highestLevel...: Int(coldest)
            default: warmest - (warmest - Int(coldest)) * Int(level) / 254
            }
        stopFade(AttributePath(ColorControl.remainingTime, endpoint: endpoint))
        setLight(ColorControl.colorTemperatureMireds, to: UInt16(mireds), endpoint: endpoint, isReported: isReported)
        // The last ones may not have been reported.
        if isReported { markChanged(AttributePath(ColorControl.colorTemperatureMireds, endpoint: endpoint)) }
        announceColors()
    }
}
