/// Keeps a device's fabrics and settings, or a controller's groups, across restarts. The bytes hold keys: protect them.
public protocol MatterStorage: Sendable {
    /// What was last saved, or `nil` the first time.
    func load() async throws -> [UInt8]?
    /// Replaces what is stored, in full or not at all.
    func save(_ bytes: [UInt8]) async throws
}

/// What a device says about itself, and its setup code.
public struct DeviceConfiguration: Hashable, Sendable {
    public var vendorID: VendorID
    public var productID: ProductID
    public let vendorName: String
    public let productName: String
    public let serialNumber: String
    /// Tells this device apart, for controllers. It must not change nor reveal the serial number.
    public let uniqueID: String
    public let hardwareVersion: UInt16
    public let hardwareVersionName: String
    public let softwareVersion: UInt32
    public let softwareVersionName: String
    /// The setup passcode. It must be different on every unit of a product.
    public var passcode: Passcode
    /// Tells the units waiting to be commissioned apart.
    public var discriminator: Discriminator
    /// How long a new device can be commissioned after it starts.
    public var commissioningTimeout = Duration.seconds(900)
    public var sessionParameters = SessionParameters()
    /// Whether the event log survives a restart. Each event is then a save of the device's state, which wears flash
    /// memory out: by default the log stays in memory.
    public var savesEventLog = false

    /// Throws ``DeviceDescriptionError/invalidLength(of:allowed:)`` for a text that controllers would refuse: in UTF-8, the
    /// names of versions have 64 bytes at most, and the other texts 32.
    public init(
        vendorID: VendorID, productID: ProductID, vendorName: String, productName: String, serialNumber: String,
        uniqueID: String, hardwareVersion: UInt16 = 1, hardwareVersionName: String = "1", softwareVersion: UInt32 = 1,
        softwareVersionName: String = "1.0", passcode: Passcode, discriminator: Discriminator
    ) throws(DeviceDescriptionError) {
        for (name, text, allowed) in [
            ("vendorName", vendorName, 0...32), ("productName", productName, 0...32),
            ("serialNumber", serialNumber, 0...32), ("uniqueID", uniqueID, 0...32),
            ("hardwareVersionName", hardwareVersionName, 1...64), ("softwareVersionName", softwareVersionName, 1...64),
        ] where !allowed.contains(text.utf8.count) {
            throw .invalidLength(of: name, allowed: allowed)
        }
        self.vendorID = vendorID
        self.productID = productID
        self.vendorName = vendorName
        self.productName = productName
        self.serialNumber = serialNumber
        self.uniqueID = uniqueID
        self.hardwareVersion = hardwareVersion
        self.hardwareVersionName = hardwareVersionName
        self.softwareVersion = softwareVersion
        self.softwareVersionName = softwareVersionName
        self.passcode = passcode
        self.discriminator = discriminator
    }

    /// The codes to print on the device.
    public var setupPayload: SetupPayload {
        SetupPayload(passcode: passcode, discriminator: discriminator, vendorID: vendorID, productID: productID)
    }
}

/// What is wrong with the description of a ``MatterDevice``.
@nonexhaustive
public enum DeviceDescriptionError: Error, Hashable, Sendable {
    /// Two endpoints have this number, or one has 0, which is the device itself.
    case endpointUsedTwice(EndpointID)
    /// An endpoint has two clusters of a kind, or a Descriptor, which the library adds.
    case clusterUsedTwice(ClusterID, endpoint: EndpointID)
    /// A light can't make these whites: mireds go from 1 to 65 279.
    case invalidWhites(ClosedRange<UInt16>)
    /// A text of the ``DeviceConfiguration`` is too long, or empty when it can't be. Lengths are in bytes of UTF-8.
    case invalidLength(of: String, allowed: ClosedRange<Int>)
}

/// A Matter device: it can be commissioned by any controller, answers its reads and commands, and reports its changes.
///
/// Keep a reference to it: it answers for as long as it exists.
///
/// ```swift
/// let device = try await MatterDevice(
///     configuration: configuration, endpoints: [.onOffLight(id: 1)], attestation: attestation,
///     transport: transport, discovery: discovery, storage: storage)
/// for await isOn in await device.values(of: OnOff.onOff, endpoint: 1) { led.isOn = isOn }
/// ```
public actor MatterDevice {
    struct FailSafe {
        var fabrics: [Fabric]
        var accessControl: TLVValue
        /// As key sets.
        var identityProtectionKeys: [FabricIndex: TLVValue]
        /// The fail-safe can't be extended beyond this (MaxCumulativeFailsafeSeconds).
        var deadline = ContinuousClock.now + .seconds(900)
        /// The fabric that armed it, or that was added under it.
        var fabric: FabricIndex?
        var credentials = Credentials.pending(root: nil, key: nil)
        var timer: Task<Void, Never>?

        /// A fail-safe serves to add or to update one fabric.
        enum Credentials {
            /// What a fabric is made of arrives piece by piece.
            case pending(root: MatterCertificate?, key: (key: SigningKey, isForUpdate: Bool)?)
            /// A fabric was added or updated.
            case used
        }
    }

    struct CommissioningWindow {
        var verifier: PasscodeVerifier
        var discriminator: Discriminator
        /// Set when an administrator opened it, with the vendor that manages its fabric. The fabric may have left since.
        var opener: (fabric: FabricIndex?, vendor: VendorID)?
        var failures = 0
        var timer: Task<Void, Never>?
    }

    struct Subscription {
        var session: UInt16
        var peer: SessionPeer
        var request: ReadRequest
        var minInterval: Duration
        var maxInterval: Duration
        var state = State.starting
        var changed: Set<AttributePath> = []
        /// The first event that was not reported yet.
        var nextEvent: UInt64
        /// An urgent event waits to be reported.
        var isUrgent = false
        var timer: Task<Void, Never>?

        enum State: Equatable {
            /// The first report is under way.
            case starting
            /// The last report ended at `since`. The next one starts at `due`, once it is planned.
            case waiting(since: ContinuousClock.Instant, due: ContinuousClock.Instant?)
            case reporting
        }
    }

    public nonisolated let configuration: DeviceConfiguration
    let endpoints: [EndpointID: DeviceEndpoint]
    let attestation: DeviceAttestation
    let layer: MessageLayer
    let discovery: any MatterDiscovery
    let port: UInt16
    private let storage: any MatterStorage
    private let defaultVerifier: PasscodeVerifier

    var fabrics: [Fabric] = []
    /// Keyed by complete paths.
    var values: [AttributePath: TLVValue] = [:]
    var groupKeySets: [FabricIndex: [UInt16: TLVValue]] = [:]
    var groups: [EndpointGroup] = []
    var groupUpdate: Task<Void, Never>?
    var scenes: [Scene] = []
    /// The last scene of each fabric on each endpoint, and whether the endpoint still is as it says.
    var currentScenes: [(key: Scene.Key, isValid: Bool)] = []
    var rebootCount: UInt16 = 0
    /// The index given last. The next fabric gets the one after, so that nobody takes it for one that left.
    var lastFabricIndex: UInt8 = 0
    /// Keyed by the paths of clusters.
    var versions: [AttributePath: UInt32] = [:]
    var failSafe: FailSafe?
    var window: CommissioningWindow?
    var isPairing = false
    /// The sessions to close after the answer under way.
    var endingSessions: Set<SessionKey> = []
    var subscriptions: [UInt32: Subscription] = [:]
    let startTime = ContinuousClock.now
    var eventLog = EventLog()
    private var observers: [Int: (path: AttributePath, continuation: AsyncStream<TLVValue>.Continuation)] = [:]
    var colorObservers: [Int: ColorObserver] = [:]
    var nextObserver = 0
    /// Keyed by the paths of the remaining times.
    var fades: [AttributePath: Fade] = [:]
    /// They count the time a light stays on, or may not be turned on again.
    var lightTimers: [EndpointID: Task<Void, Never>] = [:]
    private var identifying: [EndpointID: Task<Void, Never>] = [:]
    private var saving: Task<Void, any Error>?
    private var isStopped = false

    static let accessControlPath = AttributePath(endpoint: 0, cluster: 0x001f, attribute: 0x0000)

    /// Restores the device from `storage`, and makes it reachable. Without a fabric, it waits to be commissioned for
    /// ``DeviceConfiguration/commissioningTimeout``.
    ///
    /// Throws a ``DeviceDescriptionError`` when the endpoints contradict each other, ``MatterError/invalidState`` when what
    /// is stored can't be read, and the errors of `storage` and `discovery`.
    ///
    /// - Parameters:
    ///   - configuration: what the device says about itself.
    ///   - endpoints: its functions, such as a light. Endpoint 0 is the device itself.
    ///   - attestation: what proves that it is genuine.
    ///   - transport: a transport of its own, which it closes in the end, and also when this throws.
    ///   - discovery: a discovery of its own, which it closes in the end, and also when this throws.
    ///   - storage: where its state is kept.
    public init(
        configuration: DeviceConfiguration, endpoints: [DeviceEndpoint], attestation: DeviceAttestation,
        transport: any MatterTransport, discovery: any MatterDiscovery, storage: any MatterStorage
    ) async throws {
        let prepared: (endpoints: [EndpointID: DeviceEndpoint], verifier: PasscodeVerifier, state: [UInt8]?)
        do {
            prepared = (
                try Self.checked(endpoints, configuration), try PasscodeVerifier(passcode: configuration.passcode),
                try await storage.load()
            )
        } catch {
            await transport.close()
            await discovery.close()
            throw error
        }
        self.configuration = configuration
        self.attestation = attestation
        self.discovery = discovery
        self.storage = storage
        port = transport.localPort
        layer = MessageLayer(transport: transport, parameters: configuration.sessionParameters)
        defaultVerifier = prepared.verifier
        self.endpoints = prepared.endpoints
        for endpoint in self.endpoints.values {
            for cluster in endpoint.clusters {
                versions[AttributePath(endpoint: endpoint.id, cluster: cluster.id)] = .random(in: 0 ... .max)
                for (id, attribute) in cluster.attributes {
                    if case .stored(let value) = attribute.source {
                        values[AttributePath(endpoint: endpoint.id, cluster: cluster.id, attribute: id)] = value
                    }
                }
            }
        }
        do {
            if let bytes = prepared.state { try restore(bytes) }
            applyStartUp()
            rebootCount &+= 1
            try await launch()
        } catch {
            await close()
            throw error
        }
    }

    /// The endpoints by number, with the one of the device itself. Throws for those that contradict each other.
    private static func checked(
        _ endpoints: [DeviceEndpoint], _ configuration: DeviceConfiguration
    ) throws(DeviceDescriptionError) -> [EndpointID: DeviceEndpoint] {
        var all: [EndpointID: DeviceEndpoint] = [:]
        for endpoint in [rootEndpoint(configuration, others: endpoints)] + endpoints {
            guard all.updateValue(endpoint, forKey: endpoint.id) == nil else { throw .endpointUsedTwice(endpoint.id) }
            var clusters: Set<ClusterID> = [Descriptor.id]
            for cluster in endpoint.clusters {
                if let problem = cluster.problem { throw problem }
                guard clusters.insert(cluster.id).inserted else {
                    throw .clusterUsedTwice(cluster.id, endpoint: endpoint.id)
                }
            }
        }
        return all.mapValues { endpoint in
            var endpoint = endpoint
            endpoint.clusters.append(descriptor(of: endpoint.id, in: all))
            return endpoint
        }
    }

    deinit {
        guard !isStopped else { return }
        Task { [layer, discovery] in
            await layer.stop()
            await discovery.close()
        }
    }

    // MARK: Life

    private func launch() async throws {
        record(BasicInformation.StartUp(softwareVersion: configuration.softwareVersion))
        // Why it started is unknown.
        record(.fields([0: .uint(0)]), at: Self.bootReasonPath)
        await layer.start(
            handler: { [weak self] exchange, message in await self?.handle(message, on: exchange) },
            groupHandler: { [weak self] message in await self?.handle(message) })
        await updateGroups()
        try await save()
        if fabrics.isEmpty {
            openWindow(verifier: defaultVerifier, discriminator: configuration.discriminator, opener: nil, for: nil)
        }
        try await advertise()
    }

    /// Tells the controllers that the device leaves, then closes the sessions and the sockets. Create another device to
    /// begin again: this one then throws ``MatterError/notRunning``.
    ///
    /// A device also stops when nothing holds it anymore, like one that is unplugged. The streams of its values hold it.
    public func stop() async {
        guard !isStopped else { return }
        record(BasicInformation.ShutDown())
        await reportLast(BasicInformation.ShutDown.self) { _ in true }
        if configuration.savesEventLog { try? await save() }
        await close()
    }

    private func close() async {
        guard !isStopped else { return }
        isStopped = true
        window?.timer?.cancel()
        failSafe?.timer?.cancel()
        for id in subscriptions.keys { subscriptions[id]?.timer?.cancel() }
        subscriptions = [:]
        for task in identifying.values { task.cancel() }
        stopLights()
        for observer in observers.values { observer.continuation.finish() }
        observers = [:]
        for observer in colorObservers.values { observer.continuation.finish() }
        colorObservers = [:]
        try? await discovery.advertise([], port: port)
        await layer.stop()
        await discovery.close()
        _ = await saving?.result
    }

    func checkIsRunning() throws(MatterError) {
        if isStopped { throw .notRunning }
    }

    /// The fabrics the device belongs to.
    public var fabricIDs: [FabricID] { fabrics.map(\.fabricID) }

    /// Lets another controller commission the device with its printed code, such as after a press on a button.
    public func openCommissioningWindow(for duration: Duration = .seconds(900)) async throws {
        try checkIsRunning()
        openWindow(
            verifier: defaultVerifier, discriminator: configuration.discriminator, opener: nil, for: duration)
        try await advertise()
    }

    /// Leaves every fabric, and waits to be commissioned again.
    public func factoryReset() async throws {
        try checkIsRunning()
        failSafe?.timer?.cancel()
        failSafe = nil
        for fabric in fabrics { try await removeFabric(fabric.index, keeping: nil) }
        stopLights()
        for endpoint in endpoints.values {
            for cluster in endpoint.clusters {
                for (id, attribute) in cluster.attributes where attribute.isPersistent {
                    if case .stored(let value) = attribute.source {
                        setValue(value, at: AttributePath(endpoint: endpoint.id, cluster: cluster.id, attribute: id))
                    }
                }
            }
        }
        announceColors()
        eventLog.forgetEverything()
        await layer.closeSessions { _ in true }
        try await save()
    }

    /// Time since the device started, in whole milliseconds as in the protocol.
    var uptime: Duration { .milliseconds(Int64(clamping: UInt64.milliseconds(of: ContinuousClock.now - startTime))) }

    // MARK: Attributes

    /// The value of an attribute, or `nil` when the endpoint does not have it.
    public func value<C: Cluster, Value>(of attribute: Attribute<C, Value>, endpoint: EndpointID) -> Value? {
        values[AttributePath(attribute, endpoint: endpoint)].flatMap { try? Value(tlv: $0) }
    }

    /// Changes an attribute, and tells the subscribers. Throws when the endpoint does not have it.
    ///
    /// A light turned on or off this way, as with a button, does what it does for a command.
    public func set<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, to value: Value, endpoint: EndpointID
    ) async throws {
        try checkIsRunning()
        let path = AttributePath(attribute, endpoint: endpoint)
        guard let old = values[path] else { throw InteractionStatus.unsupportedAttribute }
        if old != value.tlv, Self.isHeldByScenes(path) { leaveScene(endpoint) }
        if path.cluster == OnOff.id, path.attribute == OnOff.onOff.id, let isOn = value as? Bool {
            switchLight(isOn, endpoint: endpoint)
        } else {
            stopFade(of: path)
            setValue(value.tlv, at: path)
            if path == AttributePath(LevelControl.currentLevel, endpoint: endpoint) { followLevel(endpoint) }
            announceColors()
        }
        if server(at: path)?.isPersistent == true { try await save() }
    }

    /// The values of an attribute: the present one, then each new one, whether a client or the app changes it.
    ///
    /// The stream ends when the device stops, and at once when the endpoint does not have the attribute.
    public func values<C: Cluster, Value>(of attribute: Attribute<C, Value>, endpoint: EndpointID) -> AsyncStream<Value>
    {
        let path = AttributePath(attribute, endpoint: endpoint)
        let (raw, continuation) = AsyncStream.makeStream(of: TLVValue.self)
        if let value = values[path] {
            let id = nextObserver
            nextObserver += 1
            observers[id] = (path, continuation)
            // It holds the device for as long as someone listens.
            continuation.onTermination = { _ in Task { await self.removeObserver(id) } }
            continuation.yield(value)
        } else {
            continuation.finish()
        }
        let (typed, output) = AsyncStream.makeStream(of: Value.self)
        let forwarding = Task {
            for await value in raw {
                if let value = try? Value(tlv: value) { output.yield(value) }
            }
            output.finish()
        }
        output.onTermination = { _ in forwarding.cancel() }
        return typed
    }

    private func removeObserver(_ id: Int) { observers[id] = nil }

    func toggle<C: Cluster>(_ attribute: Attribute<C, Bool>, endpoint: EndpointID) async throws {
        try await set(attribute, to: !(value(of: attribute, endpoint: endpoint) ?? false), endpoint: endpoint)
    }

    /// Counts Identify's time down to zero.
    func identify(for time: WholeSeconds, endpoint: EndpointID) {
        identifying.removeValue(forKey: endpoint)?.cancel()
        let path = AttributePath(Identify.identifyTime, endpoint: endpoint)
        setValue(time.tlv, at: path)
        let seconds = time.rawValue
        guard seconds > 0 else { return }
        identifying[endpoint] = Task { [weak self] in
            for left in (0..<seconds).reversed() {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                // Subscribers can count too: they hear of the start and of the end.
                await self?.setValue(left.tlv, at: path, isReported: left == 0)
            }
        }
    }

    /// Shows an effect for as long as it lasts.
    func show(_ effect: Identify.Effect, endpoint: EndpointID) {
        let isShowing = value(of: Identify.identifyTime, endpoint: endpoint) ?? .zero > .zero
        switch effect {
        case .breathe: identify(for: .seconds(15), endpoint: endpoint)
        case .channelChange: identify(for: .seconds(8), endpoint: endpoint)
        case .stop: identify(for: .zero, endpoint: endpoint)
        // The end of the effect under way.
        case .finish: if isShowing { identify(for: .seconds(1), endpoint: endpoint) }
        // A device blinks when it doesn't know the effect (application cluster specification, section 1.2.5.1).
        default: identify(for: .seconds(1), endpoint: endpoint)
        }
    }

    func setValue(_ value: TLVValue, at path: AttributePath, isReported: Bool = true) {
        guard values[path] != value else { return }
        values[path] = value
        for observer in observers.values where observer.path == path { observer.continuation.yield(value) }
        markChanged(path, isReported: isReported)
    }

    /// Records that the attribute at a complete path has another value.
    func markChanged(_ path: AttributePath, isReported: Bool = true) {
        versions[AttributePath(endpoint: path.endpoint, cluster: path.cluster), default: 0] &+= 1
        guard isReported else { return }
        for (id, subscription) in subscriptions where subscription.request.paths.contains(where: { $0.covers(path) }) {
            subscriptions[id]?.changed.insert(path)
            scheduleReport(id)
        }
    }

    // MARK: Events

    static let bootReasonPath = EventPath(endpoint: 0, cluster: 0x0033, event: 0x0003)

    /// Records that something happened, and tells the subscribers. Throws when the endpoint does not have the event, and
    /// when its fields are longer than 900 bytes.
    ///
    /// The device remembers 64 events, and forgets the oldest of the least important first. See
    /// ``DeviceConfiguration/savesEventLog`` to keep them through a restart.
    public func send<Event: ClusterEvent>(_ event: Event, endpoint: EndpointID) async throws {
        try checkIsRunning()
        let path = EventPath(Event.self, endpoint: endpoint)
        guard server(at: path) != nil else { throw InteractionStatus.unsupportedEvent }
        let fields = event.tlv
        guard fields.encoded().count <= EventLog.maximumFieldsSize else { throw InteractionStatus.resourceExhausted }
        record(fields, at: path)
        if configuration.savesEventLog { try await save() }
    }

    /// Records an event of endpoint 0.
    func record<Event: ClusterEvent>(_ event: Event) {
        record(event.tlv, at: EventPath(Event.self, endpoint: 0))
    }

    /// - Parameter fabric: set for an event that only this fabric may know of.
    func record(_ fields: TLVValue, at path: EventPath, fabric: FabricIndex? = nil) {
        guard let server = server(at: path) else { return }
        eventLog.append(path, fields, priority: server.priority, uptime: uptime, fabric: fabric)
        if !isStopped, eventLog.needsReserve { Task { try? await save() } }
        guard let entry = eventLog.entries.last else { return }
        for (id, subscription) in subscriptions
        where subscription.request.events.contains(where: { $0.isUrgent && $0.covers(path) })
            && canRead(entry, peer: subscription.peer)
        {
            subscriptions[id]?.isUrgent = true
            scheduleReport(id)
        }
    }

    func server(at path: EventPath) -> ClusterServer.EventServer? {
        guard let endpoint = path.endpoint, let cluster = path.cluster, let event = path.event else { return nil }
        return self.cluster(cluster, on: endpoint)?.events[event]
    }

    func cluster(_ id: ClusterID, on endpoint: EndpointID) -> ClusterServer? {
        endpoints[endpoint]?.clusters.first { $0.id == id }
    }

    func server(at path: AttributePath) -> ClusterServer.AttributeServer? {
        guard let endpoint = path.endpoint, let cluster = path.cluster, let attribute = path.attribute else {
            return nil
        }
        return self.cluster(cluster, on: endpoint)?.attributes[attribute]
    }

    // MARK: Advertising

    func openWindow(
        verifier: PasscodeVerifier, discriminator: Discriminator, opener: (fabric: FabricIndex?, vendor: VendorID)?,
        for duration: Duration?
    ) {
        window?.timer?.cancel()
        let duration = duration ?? configuration.commissioningTimeout
        let timer = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            await self?.closeWindow()
        }
        window = CommissioningWindow(
            verifier: verifier, discriminator: discriminator, opener: opener, timer: timer)
        markWindowChanged()
    }

    func closeWindow() async {
        guard let window else { return }
        window.timer?.cancel()
        self.window = nil
        markWindowChanged()
        try? await advertise()
    }

    func markWindowChanged() {
        for attribute in [0, 1, 2] as [AttributeID] {
            markChanged(AttributePath(endpoint: 0, cluster: 0x003c, attribute: attribute))
        }
    }

    func advertise() async throws {
        guard !isStopped else { return }
        var advertisements = fabrics.map {
            MatterAdvertisement.operational(compressedFabricID: $0.compressedID, nodeID: $0.nodeID)
        }
        if let window {
            let first = endpoints.values.filter { $0.id != 0 }.min { $0.id < $1.id }
            advertisements.append(
                .commissionable(
                    discriminator: window.discriminator, vendorID: configuration.vendorID,
                    productID: configuration.productID, deviceType: first?.deviceTypes.first?.id,
                    name: configuration.productName, isEnhanced: window.opener != nil))
        }
        try await discovery.advertise(advertisements, port: port)
    }

    // MARK: Storage

    /// Saves the state, after any save under way. Nothing is saved while a fail-safe could still undo it.
    func save() async throws {
        guard failSafe == nil else { return }
        let settings = values.filter { server(at: $0.key)?.isPersistent == true }
        let bytes = TLVValue.fields([
            0: .uint(1), 1: .array(fabrics.map(\.tlv)),
            2: .array(settings.map { .fields([0: $0.key.tlv(), 1: $0.value]) }),
            3: .array(
                groupKeySets.flatMap { fabric, sets in sets.values.map { .fields([0: fabric.tlv, 1: $0]) } }),
            4: rebootCount.tlv, 5: lastFabricIndex.tlv, 6: eventLog.reserveNumbers().tlv,
            7: configuration.savesEventLog ? .array(eventLog.entries.map(\.tlv)) : nil, 8: .array(groups.map(\.tlv)),
            9: .array(scenes.map(\.tlv)),
        ]).encoded()
        let previous = saving
        let storage = storage
        let task = Task {
            _ = await previous?.result
            try await storage.save(bytes)
        }
        saving = task
        try await task.value
    }

    private func restore(_ bytes: [UInt8]) throws {
        do {
            let tlv = try TLVValue(decoding: bytes)
            guard try tlv.field(0).unsigned(UInt8.self) == 1 else { throw MatterError.invalidState }
            fabrics = try tlv.field(1).elements().map { try Fabric(tlv: $0) }
            for setting in try tlv.field(2).elements() {
                let path = try AttributePath(tlv: setting.field(0))
                // An attribute that an update removed is dropped.
                if server(at: path)?.isPersistent == true { values[path] = try setting.field(1) }
            }
            for item in try tlv.field(3).elements() {
                let set = try item.field(1)
                groupKeySets[try FabricIndex(tlv: item.field(0)), default: [:]][try set.field(0).unsigned()] = set
            }
            // Older versions had no groups.
            groups = try tlv[8]?.elements().compactMap { try EndpointGroup(tlv: $0).keeping(where: hasGroups) } ?? []
            // Version 0.7 is the first with scenes.
            scenes =
                try tlv[9]?.elements().map { try Scene(tlv: $0) }
                .filter { cluster(ScenesManagement.id, on: $0.key.endpoint) != nil } ?? []
            rebootCount = try tlv.field(4).unsigned()
            // Version 0.1.0 did not keep it.
            lastFabricIndex = try tlv[5]?.unsigned() ?? fabrics.map(\.index.rawValue).max() ?? 0
            let events = configuration.savesEventLog ? try tlv[7]?.elements() ?? [] : []
            eventLog = EventLog(
                // An event that an update removed is dropped.
                entries: try events.map { try EventLog.Entry(tlv: $0) }.filter { server(at: $0.record.path) != nil },
                nextNumber: try tlv[6]?.unsigned() ?? 0)
        } catch {
            throw MatterError.invalidState
        }
    }
}

extension AttributePath {
    /// Whether a path that may have wildcards includes a complete one.
    func covers(_ path: AttributePath) -> Bool {
        (endpoint == nil || endpoint == path.endpoint) && (cluster == nil || cluster == path.cluster)
            && (attribute == nil || attribute == path.attribute)
    }
}
