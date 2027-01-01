/// A change of brightness under way.
struct Fade {
    var from: UInt8
    var to: UInt8
    var start: ContinuousClock.Instant
    var duration: Duration
    /// The light goes off at the lowest level.
    var turnsOff: Bool
    /// When the subscribers last heard of the level.
    var lastReport: ContinuousClock.Instant
    var task: Task<Void, Never>?
}

/// What the commands of On/Off and Level Control have in common.
extension MatterDevice {
    private static let lowestLevel: UInt8 = 1
    private static let highestLevel: UInt8 = 254

    /// Changes an attribute that the endpoint may not have: a cluster of the app's own can have the number of On/Off.
    private func setLight<Value>(
        _ attribute: Attribute<Value>, to value: Value, endpoint: EndpointID, isReported: Bool = true
    ) {
        let path = AttributePath(attribute, endpoint: endpoint)
        guard values[path] != nil else { return }
        setValue(value.tlv, at: path, isReported: isReported)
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
        }
    }

    /// Ends what is under way on the lights.
    func stopLights() {
        for endpoint in endpoints.keys { stopFade(endpoint) }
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
            if value(of: OnOff.onTime, endpoint: endpoint) == 0 {
                setLight(OnOff.offWaitTime, to: 0, endpoint: endpoint)
            }
        } else {
            setLight(OnOff.onTime, to: 0, endpoint: endpoint)
        }
        updateLightTimer(endpoint)
        guard movesLevel, wasOn != isOn else { return }
        stopFade(endpoint)
        // Without `OnLevel`, a light comes back as bright as it was.
        if let onLevel = value(of: LevelControl.onLevel, endpoint: endpoint) ?? nil {
            setLight(LevelControl.currentLevel, to: isOn ? onLevel : Self.lowestLevel, endpoint: endpoint)
        }
    }

    /// Turns the light on for a while. After that, and for another while, the same command does not turn it on again.
    func turnOn(_ command: OnOff.OnWithTimedOff, endpoint: EndpointID) {
        let isOn = isOn(endpoint)
        if command.onlyWhenOn, !isOn { return }
        let wait = value(of: OnOff.offWaitTime, endpoint: endpoint) ?? 0
        if !isOn, wait > 0 {
            setLight(OnOff.offWaitTime, to: min(wait, command.offWaitTime), endpoint: endpoint)
        } else {
            if !isOn { switchLight(true, endpoint: endpoint) }
            let left = value(of: OnOff.onTime, endpoint: endpoint) ?? 0
            setLight(OnOff.onTime, to: max(left, command.onTime), endpoint: endpoint)
            setLight(OnOff.offWaitTime, to: command.offWaitTime, endpoint: endpoint)
        }
        updateLightTimer(endpoint)
    }

    /// The time that runs now: `OnTime` while the light is on, `OffWaitTime` while it is off. 0xffff never ends.
    private func runningTime(_ endpoint: EndpointID) -> (attribute: Attribute<UInt16>, left: UInt16)? {
        let attribute = isOn(endpoint) ? OnOff.onTime : OnOff.offWaitTime
        guard let left = value(of: attribute, endpoint: endpoint), left > 0, left < 0xffff else { return nil }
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
        setLight(attribute, to: left - 1, endpoint: endpoint, isReported: left == 1)
        guard left == 1 else { return true }
        if attribute == OnOff.onTime {
            setLight(OnOff.offWaitTime, to: 0, endpoint: endpoint)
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
        var options: LevelControl.OptionsChange
    }

    /// Whether a command that leaves the light on or off has an effect.
    private func acceptsLevel(_ options: LevelControl.OptionsChange, endpoint: EndpointID) -> Bool {
        let stored = value(of: LevelControl.options, endpoint: endpoint) ?? 0
        return isOn(endpoint) || options.applied(to: stored) & 1 != 0
    }

    func moveLevel(_ movement: LevelMovement, endpoint: EndpointID) {
        guard movement.changesOnOff || acceptsLevel(movement.options, endpoint: endpoint) else { return }
        stopFade(endpoint)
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

        let distance = abs(Int(target) - Int(current ?? target))
        let duration = movement.rate.map { .seconds(distance) / Int($0) } ?? movement.duration
        let turnsOff = movement.changesOnOff && target == Self.lowestLevel
        guard let current, distance > 0, duration > .zero else {
            setLight(LevelControl.currentLevel, to: target, endpoint: endpoint)
            if turnsOff { switchLight(false, endpoint: endpoint, movesLevel: false) }
            return
        }
        let now = ContinuousClock.now
        var fade = Fade(
            from: current, to: target, start: now, duration: duration, turnsOff: turnsOff, lastReport: now)
        // One level at a time, but no more than 50 a second.
        let pause = max(duration / distance, .milliseconds(20))
        fade.task = Task { [weak self] in
            repeat {
                do { try await Task.sleep(for: pause) } catch { return }
            } while await self?.advanceFade(endpoint) == true
        }
        fades[endpoint] = fade
        setRemainingTime(duration, endpoint: endpoint, isReported: duration > .seconds(1))
    }

    /// The command Stop.
    func stopLevel(_ options: LevelControl.OptionsChange, changesOnOff: Bool, endpoint: EndpointID) {
        if changesOnOff || acceptsLevel(options, endpoint: endpoint) { stopFade(endpoint) }
    }

    /// Leaves the light as bright as it is now.
    func stopFade(_ endpoint: EndpointID) {
        guard let fade = fades.removeValue(forKey: endpoint) else { return }
        fade.task?.cancel()
        setRemainingTime(.zero, endpoint: endpoint, isReported: true)
        // The last levels may not have been reported.
        markChanged(AttributePath(LevelControl.currentLevel, endpoint: endpoint))
    }

    /// Returns whether the fade goes on.
    private func advanceFade(_ endpoint: EndpointID) async -> Bool {
        guard !Task.isCancelled, let fade = fades[endpoint] else { return false }
        let now = ContinuousClock.now
        let elapsed = now - fade.start
        guard elapsed < fade.duration else {
            setLight(LevelControl.currentLevel, to: fade.to, endpoint: endpoint)
            stopFade(endpoint)
            if fade.turnsOff { switchLight(false, endpoint: endpoint, movesLevel: false) }
            // The levels in between are not worth a write to the storage.
            try? await save()
            return false
        }
        let way = Double(Int(fade.to) - Int(fade.from)) * (elapsed / fade.duration)
        // At most one report a second: the level has the quality "quieter reporting".
        let isReported = now - fade.lastReport >= .seconds(1)
        if isReported { fades[endpoint]?.lastReport = now }
        setLight(
            LevelControl.currentLevel, to: UInt8(Int(fade.from) + Int(way)), endpoint: endpoint,
            isReported: isReported)
        setRemainingTime(fade.duration - elapsed, endpoint: endpoint, isReported: false)
        return true
    }

    /// In tenths of a second, rounded up.
    private func setRemainingTime(_ time: Duration, endpoint: EndpointID, isReported: Bool) {
        let tenths = (time / .milliseconds(100)).rounded(.up)
        setLight(
            LevelControl.remainingTime, to: UInt16(min(tenths, 65_534)), endpoint: endpoint, isReported: isReported)
    }
}
