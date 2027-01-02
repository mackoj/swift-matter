/// A state that an endpoint remembers, to come back to it.
struct Scene: Equatable {
    /// A scene belongs to an endpoint and to a fabric, which numbers it within a group.
    struct Key: Equatable {
        var fabric: FabricIndex
        var endpoint: EndpointID
        /// 0 for the scenes of no group.
        var group: GroupID
        var id: UInt8
    }

    var key: Key
    var name: String
    /// In milliseconds.
    var transitionTime: UInt32
    var states: [ScenesManagement.ClusterState]

    /// What a light was before it went off with an effect.
    static let global: (group: GroupID, id: UInt8) = (0, 0)

    var tlv: TLVValue {
        .fields([
            0: key.endpoint.tlv, 1: key.group.tlv, 2: key.id.tlv, 3: name.tlv, 4: transitionTime.tlv, 5: states.tlv,
            0xfe: key.fabric.tlv,
        ])
    }

    init(tlv: TLVValue) throws(TLVError) {
        key = Key(
            fabric: try .init(tlv: tlv.field(0xfe)), endpoint: try .init(tlv: tlv.field(0)),
            group: try .init(tlv: tlv.field(1)), id: try .init(tlv: tlv.field(2)))
        name = try .init(tlv: tlv.field(3))
        transitionTime = try .init(tlv: tlv.field(4))
        states = try .init(tlv: tlv.field(5))
    }

    init(key: Key, name: String, transitionTime: UInt32, states: [ScenesManagement.ClusterState]) {
        self.key = key
        self.name = name
        self.transitionTime = transitionTime
        self.states = states
    }
}

/// What the Scenes Management cluster does (application cluster specification, section 1.4).
extension MatterDevice {
    /// For each endpoint, all fabrics together.
    static let maximumScenes = 16
    /// A fabric may take half of the room, less one (section 1.4.8.2).
    private static let maximumScenesOfAFabric = (maximumScenes - 1) / 2

    // MARK: Commands

    func addScene(_ command: ScenesManagement.AddScene, context: CommandContext) async throws -> InteractionStatus {
        let key = try key(command.groupID, command.sceneID, context)
        guard command.transitionTime <= 60_000_000, command.sceneName.utf8.count <= 16, key.id != 0xff else {
            return .constraintError
        }
        guard try isInGroup(key.group, context),
            let states = accepted(command.extensionFieldSetStructs, on: key.endpoint)
        else { return .invalidCommand }
        let scene = Scene(key: key, name: command.sceneName, transitionTime: command.transitionTime, states: states)
        guard store(scene) else { return .resourceExhausted }
        markScenesChanged(key.endpoint)
        try await save()
        return .success
    }

    func viewScene(
        _ command: ScenesManagement.ViewScene, context: CommandContext
    ) throws -> ScenesManagement.ViewSceneResponse {
        let (status, scene) = try find(command.groupID, command.sceneID, context)
        return .init(
            status: status, groupID: command.groupID, sceneID: command.sceneID, transitionTime: scene?.transitionTime,
            sceneName: scene?.name, extensionFieldSetStructs: scene?.states)
    }

    func removeScene(
        _ command: ScenesManagement.RemoveScene, context: CommandContext
    ) async throws -> InteractionStatus {
        let (status, scene) = try find(command.groupID, command.sceneID, context)
        guard let scene else { return status }
        removeScenes { $0 == scene.key }
        try await save()
        return .success
    }

    func removeAllScenes(of group: GroupID, context: CommandContext) async throws -> InteractionStatus {
        guard try isInGroup(group, context) else { return .invalidCommand }
        let index = try fabric(context)
        removeScenes { $0.fabric == index && $0.endpoint == context.endpoint && $0.group == group }
        try await save()
        return .success
    }

    /// Remembers what the endpoint is now. A scene that exists keeps its name and its time.
    func storeScene(_ group: GroupID, _ id: UInt8, context: CommandContext) async throws -> InteractionStatus {
        let (status, old) = try find(group, id, context)
        guard status == .success || status == .notFound else { return status }
        let key = try key(group, id, context)
        let scene = Scene(
            key: key, name: old?.name ?? "", transitionTime: old?.transitionTime ?? 0, states: states(of: key.endpoint))
        guard store(scene) else { return .resourceExhausted }
        setCurrentScene(key)
        try await save()
        return .success
    }

    /// Comes back to a scene, in a time of its own or in another, in milliseconds.
    func recallScene(
        _ group: GroupID, _ id: UInt8, transitionTime: UInt32? = nil, context: CommandContext
    ) async throws -> InteractionStatus {
        let (status, scene) = try find(group, id, context)
        guard let scene else { return status }
        apply(scene, in: .milliseconds(transitionTime ?? scene.transitionTime))
        setCurrentScene(scene.key)
        try await save()
        return .success
    }

    func sceneMembership(
        of group: GroupID, context: CommandContext
    ) throws -> ScenesManagement.GetSceneMembershipResponse {
        guard try isInGroup(group, context) else { return .init(status: .invalidCommand, groupID: group) }
        let index = try fabric(context)
        let known = scenes.map(\.key).filter {
            $0.fabric == index && $0.endpoint == context.endpoint && $0.group == group
        }
        return .init(
            status: .success, capacity: UInt8(room(for: index, on: context.endpoint)), groupID: group,
            sceneList: known.map(\.id).sorted())
    }

    /// Copies a scene, or all those of a group, within the endpoint. What is there already is replaced.
    func copyScene(_ command: ScenesManagement.CopyScene, context: CommandContext) async throws -> InteractionStatus {
        guard command.sceneIdentifierFrom != 0xff, command.sceneIdentifierTo != 0xff else { return .constraintError }
        guard try isInGroup(command.groupIdentifierFrom, context), try isInGroup(command.groupIdentifierTo, context)
        else { return .invalidCommand }
        let from = try key(command.groupIdentifierFrom, command.sceneIdentifierFrom, context)
        var copies = scenes.filter {
            command.copiesAll
                ? $0.key.fabric == from.fabric && $0.key.endpoint == from.endpoint && $0.key.group == from.group
                : $0.key == from
        }
        guard command.copiesAll || !copies.isEmpty else { return .notFound }
        for position in copies.indices {
            copies[position].key.group = command.groupIdentifierTo
            if !command.copiesAll { copies[position].key.id = command.sceneIdentifierTo }
        }
        // All of them or none.
        let added = copies.count { copy in !scenes.contains { $0.key == copy.key } }
        guard added <= room(for: from.fabric, on: from.endpoint) else { return .resourceExhausted }
        for copy in copies { _ = store(copy) }
        markScenesChanged(from.endpoint)
        try await save()
        return .success
    }

    /// The command OffWithEffect: the light remembers what it was.
    func turnOffKeepingScene(_ context: CommandContext) async throws {
        if value(of: OnOff.globalSceneControl, endpoint: context.endpoint) == true, hasScenes(context.endpoint),
            context.fabric != nil
        {
            // Without room for it, the light still goes off.
            _ = try await storeScene(Scene.global.group, Scene.global.id, context: context)
        }
        try await context.set(OnOff.onOff, to: false)
        try await context.set(OnOff.globalSceneControl, to: false)
    }

    /// The command OnWithRecallGlobalScene: the light is again what it was.
    func turnOnRecallingScene(_ context: CommandContext) async throws {
        guard value(of: OnOff.globalSceneControl, endpoint: context.endpoint) == false else { return }
        if hasScenes(context.endpoint), context.fabric != nil,
            try await recallScene(Scene.global.group, Scene.global.id, context: context) == .success
        {
            try await context.set(OnOff.globalSceneControl, to: true)
        } else {
            try await context.set(OnOff.onOff, to: true)
        }
    }

    private func hasScenes(_ endpoint: EndpointID) -> Bool { cluster(ScenesManagement.id, on: endpoint) != nil }

    // MARK: The table

    private func key(_ group: GroupID, _ id: UInt8, _ context: CommandContext) throws -> Scene.Key {
        Scene.Key(fabric: try fabric(context), endpoint: context.endpoint, group: group, id: id)
    }

    private func isInGroup(_ group: GroupID, _ context: CommandContext) throws -> Bool {
        try group == 0 || groups(of: context).contains { $0.id == group }
    }

    private func find(
        _ group: GroupID, _ id: UInt8, _ context: CommandContext
    ) throws -> (status: InteractionStatus, scene: Scene?) {
        guard id != 0xff else { return (.constraintError, nil) }
        guard try isInGroup(group, context) else { return (.invalidCommand, nil) }
        let key = try key(group, id, context)
        let scene = scenes.first { $0.key == key }
        return (scene == nil ? .notFound : .success, scene)
    }

    /// How many more scenes a fabric can add to an endpoint.
    private func room(for fabric: FabricIndex, on endpoint: EndpointID) -> Int {
        let scenes = scenes.filter { $0.key.endpoint == endpoint }
        let own = scenes.count { $0.key.fabric == fabric }
        return max(min(Self.maximumScenesOfAFabric - own, Self.maximumScenes - scenes.count), 0)
    }

    /// Returns false when there is no room.
    private func store(_ scene: Scene) -> Bool {
        if let position = scenes.firstIndex(where: { $0.key == scene.key }) {
            scenes[position] = scene
        } else {
            guard room(for: scene.key.fabric, on: scene.key.endpoint) > 0 else { return false }
            scenes.append(scene)
        }
        return true
    }

    func removeScenes(where isRemoved: (Scene.Key) -> Bool) {
        for endpoint in Set(scenes.map(\.key).filter(isRemoved).map(\.endpoint)) { markScenesChanged(endpoint) }
        scenes.removeAll { isRemoved($0.key) }
        for (position, current) in currentScenes.enumerated() where isRemoved(current.key) {
            currentScenes[position].isValid = false
        }
    }

    /// Forgets the scenes of a fabric that leaves.
    func forgetScenes(of fabric: FabricIndex) {
        removeScenes { $0.fabric == fabric }
        currentScenes.removeAll { $0.key.fabric == fabric }
    }

    // MARK: The current scene

    private static func informationPath(_ endpoint: EndpointID) -> AttributePath {
        AttributePath(ScenesManagement.fabricSceneInfo, endpoint: endpoint)
    }

    private func markScenesChanged(_ endpoint: EndpointID) { markChanged(Self.informationPath(endpoint)) }

    private func setCurrentScene(_ key: Scene.Key) {
        currentScenes.removeAll { $0.key.endpoint == key.endpoint && $0.key.fabric == key.fabric }
        currentScenes.append((key, true))
        markScenesChanged(key.endpoint)
    }

    /// Something else than a scene changes the endpoint: it isn't as its current scene says anymore, for any fabric.
    func leaveScene(_ endpoint: EndpointID) {
        var hasChanged = false
        for (position, current) in currentScenes.enumerated() where current.key.endpoint == endpoint && current.isValid
        {
            currentScenes[position].isValid = false
            hasChanged = true
        }
        if hasChanged { markScenesChanged(endpoint) }
    }

    func sceneInformation(on endpoint: EndpointID) -> TLVValue {
        fabrics.map { fabric in
            let current = currentScenes.first { $0.key.endpoint == endpoint && $0.key.fabric == fabric.index }
            return ScenesManagement.SceneInfo(
                sceneCount: UInt8(scenes.count { $0.key.endpoint == endpoint && $0.key.fabric == fabric.index }),
                currentScene: current?.key.id ?? 0, currentGroup: current?.key.group ?? 0,
                sceneValid: current?.isValid ?? false,
                remainingCapacity: UInt8(room(for: fabric.index, on: endpoint)), fabricIndex: fabric.index)
        }.tlv
    }

    // MARK: What a scene holds

    /// The attributes that the specification lets a scene hold, among those of our lights: how wide they are, and their
    /// highest value.
    private static let scenable: [(cluster: ClusterID, attribute: AttributeID, isWide: Bool, maximum: UInt16)] = [
        (OnOff.id, OnOff.onOff.id, false, 1),
        (LevelControl.id, LevelControl.currentLevel.id, false, 254),
        (ColorControl.id, ColorControl.currentX.id, true, 0xfeff),
        (ColorControl.id, ColorControl.currentY.id, true, 0xfeff),
        (ColorControl.id, ColorControl.currentSaturation.id, false, 254),
        (ColorControl.id, ColorControl.colorTemperatureMireds.id, true, 0xfeff),
        (ColorControl.id, ColorControl.enhancedColorMode.id, false, 3),
    ]

    static func isHeldByScenes(_ path: AttributePath) -> Bool {
        scenable.contains { $0.cluster == path.cluster && $0.attribute == path.attribute }
    }

    /// What the endpoint is now.
    private func states(of endpoint: EndpointID) -> [ScenesManagement.ClusterState] {
        // A scene can't hold an 8-bit hue, so that the color is held as x and y.
        var replaced: [AttributeID: UInt16] = [:]
        if let color = color(endpoint: endpoint), color.mode == .hueAndSaturation,
            case .xy(let x, let y) = color.converted(to: .xy)
        {
            replaced = [
                ColorControl.currentX.id: x, ColorControl.currentY.id: y,
                ColorControl.enhancedColorMode.id: UInt16(ColorControl.Mode.xy.rawValue),
            ]
        }
        var states: [ScenesManagement.ClusterState] = []
        for (cluster, attribute, isWide, _) in Self.scenable {
            guard let raw = values[AttributePath(endpoint: endpoint, cluster: cluster, attribute: attribute)] else {
                continue
            }
            let held = (cluster == ColorControl.id ? replaced[attribute] : nil)
            let value: UInt16? = held ?? (raw == .bool(true) ? 1 : raw == .bool(false) ? 0 : try? raw.unsigned())
            guard let value else { continue }
            if states.last?.clusterID != cluster { states.append(.init(clusterID: cluster, attributeValueList: [])) }
            states[states.count - 1].attributeValueList.append(.init(attribute, value, isWide: isWide))
        }
        return states
    }

    /// What a client wants a scene to hold, with the values that are too high brought down. What is for a cluster that the
    /// endpoint lacks is left out. Returns `nil` when something else is wrong.
    private func accepted(
        _ states: [ScenesManagement.ClusterState], on endpoint: EndpointID
    ) -> [ScenesManagement.ClusterState]? {
        var accepted: [ScenesManagement.ClusterState] = []
        for var state in states where cluster(state.clusterID, on: endpoint) != nil {
            for (position, item) in state.attributeValueList.enumerated() {
                let path = AttributePath(endpoint: endpoint, cluster: state.clusterID, attribute: item.attributeID)
                guard values[path] != nil,
                    let kind = Self.scenable.first(where: {
                        $0.cluster == state.clusterID && $0.attribute == item.attributeID
                    }), let value = item.value(isWide: kind.isWide)
                else { return nil }
                state.attributeValueList[position] = .init(
                    item.attributeID, min(value, kind.maximum), isWide: kind.isWide)
            }
            accepted.removeAll { $0.clusterID == state.clusterID }
            accepted.append(state)
        }
        return accepted
    }

    private func apply(_ scene: Scene, in time: Duration) {
        let endpoint = scene.key.endpoint
        func value<C: Cluster, Value>(_ attribute: Attribute<C, Value>) -> UInt16? {
            let state = scene.states.first { $0.clusterID == C.id }
            guard let item = state?.attributeValueList.first(where: { $0.attributeID == attribute.id }) else {
                return nil
            }
            return item.valueUnsigned16 ?? item.valueUnsigned8.map(UInt16.init)
        }

        let isOn = value(OnOff.onOff).map { $0 == 1 }
        if isOn == true { switchLight(true, endpoint: endpoint, movesLevel: false) }
        if let level = value(LevelControl.currentLevel) {
            moveLevel(
                .init(target: .level(UInt8(level)), duration: time, changesOnOff: false, options: .evenWhenOff),
                endpoint: endpoint)
        }
        if let change = colorChange(
            mode: value(ColorControl.enhancedColorMode), x: value(ColorControl.currentX),
            y: value(ColorControl.currentY), saturation: value(ColorControl.currentSaturation),
            mireds: value(ColorControl.colorTemperatureMireds), in: time)
        {
            moveColor(change, options: .evenWhenOff, endpoint: endpoint)
        }
        if isOn == false {
            // A light that dims goes off once it has.
            let path = AttributePath(LevelControl.remainingTime, endpoint: endpoint)
            if fades[path] != nil {
                fades[path]?.turnsOff = true
            } else {
                switchLight(false, endpoint: endpoint, movesLevel: false)
            }
        }
    }

    /// A scene may hold several forms of a color. Its mode tells which one counts.
    private func colorChange(
        mode: UInt16?, x: UInt16?, y: UInt16?, saturation: UInt16?, mireds: UInt16?, in time: Duration
    ) -> ColorMovement? {
        let mode = mode.flatMap { ColorControl.Mode(rawValue: UInt8($0)) }
        if let x, let y, mode == nil || mode == .xy {
            return .change(.xy, [.x(.to(Int(x), time)), .y(.to(Int(y), time))])
        }
        if let mireds, mode == nil || mode == .temperature {
            return .change(.temperature, [.temperature(.to(Int(mireds), time))])
        }
        if let saturation, mode == nil || mode == .hueAndSaturation {
            return .change(.hueAndSaturation, [.saturation(.to(Int(saturation), time))])
        }
        return nil
    }
}

extension ScenesManagement.AttributeState {
    fileprivate init(_ id: AttributeID, _ value: UInt16, isWide: Bool) {
        self.init(
            attributeID: id, valueUnsigned8: isWide ? nil : UInt8(truncatingIfNeeded: value),
            valueUnsigned16: isWide ? value : nil)
    }

    /// The value, when it is there alone and as wide as the attribute.
    fileprivate func value(isWide: Bool) -> UInt16? {
        guard case .structure(let fields) = tlv, fields.count == 2 else { return nil }
        return isWide ? valueUnsigned16 : valueUnsigned8.map(UInt16.init)
    }
}

extension ClusterServer {
    /// Lets controllers store what the endpoint is, and come back to it: on or off, its brightness and its color.
    ///
    /// For an endpoint with ``groups()``. It is provisional in Matter 1.6.1, whose lights and plugs need it nevertheless.
    public static func scenes() -> ClusterServer {
        typealias Scenes = ScenesManagement
        var cluster = ClusterServer.Builder<Scenes>(revision: 1, features: [.sceneNames])
        cluster.add(Scenes.sceneTableSize, UInt16(MatterDevice.maximumScenes))
        cluster.on(Scenes.AddScene.self, privilege: .manage) { command, context in
            let status = try await context.device.addScene(command, context: context)
            return .init(status: status, groupID: command.groupID, sceneID: command.sceneID)
        }
        cluster.on(Scenes.ViewScene.self) { command, context in
            try await context.device.viewScene(command, context: context)
        }
        cluster.on(Scenes.RemoveScene.self, privilege: .manage) { command, context in
            let status = try await context.device.removeScene(command, context: context)
            return .init(status: status, groupID: command.groupID, sceneID: command.sceneID)
        }
        cluster.on(Scenes.RemoveAllScenes.self, privilege: .manage) { command, context in
            let status = try await context.device.removeAllScenes(of: command.groupID, context: context)
            return .init(status: status, groupID: command.groupID)
        }
        cluster.on(Scenes.StoreScene.self, privilege: .manage) { command, context in
            let status = try await context.device.storeScene(command.groupID, command.sceneID, context: context)
            return .init(status: status, groupID: command.groupID, sceneID: command.sceneID)
        }
        cluster.on(Scenes.RecallScene.self) { command, context in
            let status = try await context.device.recallScene(
                command.groupID, command.sceneID, transitionTime: command.transitionTime ?? nil, context: context)
            guard status == .success else { throw status }
            return NoFields()
        }
        cluster.on(Scenes.GetSceneMembership.self) { command, context in
            try await context.device.sceneMembership(of: command.groupID, context: context)
        }
        cluster.on(Scenes.CopyScene.self, privilege: .manage) { command, context in
            let status = try await context.device.copyScene(command, context: context)
            return .init(
                status: status, groupIdentifierFrom: command.groupIdentifierFrom,
                sceneIdentifierFrom: command.sceneIdentifierFrom)
        }
        var server = cluster.server
        server.attributes[Scenes.fabricSceneInfo.id] = ClusterServer.AttributeServer(
            source: .computed { device, endpoint, _ in device.sceneInformation(on: endpoint) },
            sensitiveFields: [1, 2, 3])
        return server
    }
}
