/// Adds Matter devices to a fabric and talks to them.
///
/// ```swift
/// let controller = await MatterController(authority: authority, transport: transport, discovery: discovery)
/// let light = try await controller.commission(code: "MT:…", attestation: policy)
/// try await light.invoke(OnOff.Toggle(), endpoint: 1)
/// ```
///
/// Create one when the app starts, and keep it: it works from then on, until ``stop()``. It also stops when nothing holds
/// it anymore, and its nodes and their streams do.
public actor MatterController {
    private struct SubscriptionKey: Hashable {
        var node: NodeID
        var id: UInt32
    }

    private struct Subscription {
        /// The call to ``follow`` that opened it.
        var follower: Int
        var feed: AsyncStream<InteractionClient.Report>.Continuation
    }

    public nonisolated let authority: FabricAuthority
    let layer: MessageLayer
    private let discovery: any MatterDiscovery
    private var sessions: [NodeID: UInt16] = [:]
    private var connections: [NodeID: Task<UInt16, any Error>] = [:]
    private var lastAddresses: [NodeID: PeerAddress] = [:]
    private var subscriptions: [SubscriptionKey: Subscription] = [:]
    private var nextFollower = 0
    /// The followers that wait before they try a node again.
    private var waits: [Int: (node: NodeID, sleep: Task<Void, any Error>)] = [:]
    private(set) var limits: [NodeID: PathLimits] = [:]
    private(set) var isStopped = false

    /// How late a report may be before the node is taken for lost.
    var reportMargin = Duration.seconds(10)

    /// How long to look for a node on the network.
    static let searchTimeout = Duration.seconds(45)

    /// Creates a controller, which listens at once.
    ///
    /// - Parameters:
    ///   - authority: the fabric.
    ///   - transport: a transport of its own, which it closes in the end.
    ///   - discovery: a discovery of its own, which it closes in the end.
    ///   - sessionParameters: how long nodes should wait for this one.
    public init(
        authority: FabricAuthority, transport: any MatterTransport, discovery: any MatterDiscovery,
        sessionParameters: SessionParameters = SessionParameters()
    ) async {
        self.authority = authority
        self.discovery = discovery
        layer = MessageLayer(transport: transport, parameters: sessionParameters)
        await layer.start { [weak self] exchange, message in await self?.handle(message, on: exchange) }
    }

    deinit {
        guard !isStopped else { return }
        Task { [layer, discovery] in
            await layer.stop()
            await discovery.close()
        }
    }

    /// Closes the sessions and the sockets, and ends the subscriptions. Create another controller to begin again: this
    /// one then throws ``NodeError/notRunning`` or ``CommissioningError/notRunning``.
    public func stop() async {
        guard !isStopped else { return }
        isStopped = true
        for connection in connections.values { connection.cancel() }
        for subscription in subscriptions.values { subscription.feed.finish() }
        for wait in waits.values { wait.sleep.cancel() }
        subscriptions = [:]
        await layer.stop()
        await discovery.close()
    }

    /// A node already commissioned. Nothing is sent until it is used.
    public nonisolated func node(_ id: NodeID) -> MatterNode { MatterNode(id: id, controller: self) }

    /// The devices around that wait to be commissioned, until the stream is dropped.
    public func commissionableNodes() async throws -> AsyncStream<CommissionableNode> {
        guard !isStopped else { throw NodeError.notRunning }
        let nodes = try await discovery.commissionableNodes()
        let (stream, continuation) = AsyncStream.makeStream(of: CommissionableNode.self)
        let forwarding = Task {
            for await node in nodes { continuation.yield(node) }
            continuation.finish()
        }
        // The controller, and with it the search, lasts as long as the stream.
        continuation.onTermination = { [self] _ in
            forwarding.cancel()
            _ = self
        }
        return stream
    }

    // MARK: Sessions

    /// A session with a commissioned node: the one already open, or a new one.
    func connect(to node: NodeID) async throws -> UInt16 {
        guard !isStopped else { throw ProtocolError.notRunning }
        if let session = sessions[node], await layer.isOpen(session) { return session }
        // Callers that arrive together share the attempt, which goes on when one of them is cancelled.
        let connection =
            connections[node]
            ?? Task {
                defer { connections[node] = nil }
                let session = try await openSession(to: node)
                sessions[node] = session
                return session
            }
        connections[node] = connection
        let (end, signal) = AsyncStream.makeStream(of: Never.self)
        Task {
            _ = await connection.result
            signal.finish()
        }
        for await _ in end {}
        try Task.checkCancellation()
        do { return try await connection.value } catch {
            throw isStopped ? ProtocolError.notRunning : error
        }
    }

    private func openSession(to node: NodeID) async throws -> UInt16 {
        let fabric = authority.fabric
        let layer = layer
        var failure: any Error = ProtocolError.notFound
        if let address = lastAddresses[node] {
            do { return try await CASE.initiate(to: node, at: address, fabric: fabric, on: layer) } catch {
                failure = error
            }
        }
        lastAddresses[node] = nil
        // Who is there now doesn't know this fabric: the node was reset, unless it moved and is soon found elsewhere.
        let isReset = failure as? ProtocolError == .sessionRefused(code: StatusReport.noSharedRoot.code)
        if !isReset { failure = ProtocolError.notFound }
        let found = try await discovery.addresses(of: node, compressedFabricID: fabric.compressedID)
        let (session, address) = try await Self.firstSuccess(
            at: found, within: isReset ? .seconds(5) : Self.searchTimeout, otherwise: failure
        ) { address in
            try await CASE.initiate(to: node, at: address, fabric: fabric, on: layer)
        }
        lastAddresses[node] = address
        return session
    }

    /// Forgets a session that no longer answers.
    func drop(_ session: UInt16, of node: NodeID) async {
        if sessions[node] == session { sessions[node] = nil }
        await layer.closeSession(session)
    }

    /// Tries each address as it is found, until one works.
    private static func firstSuccess(
        at found: AsyncStream<[PeerAddress]>, within time: Duration = searchTimeout,
        otherwise failure: any Error = ProtocolError.notFound, _ attempt: (PeerAddress) async throws -> UInt16
    ) async throws -> (UInt16, PeerAddress) {
        let (queue, feed) = AsyncStream.makeStream(of: [PeerAddress].self)
        @Sendable func end(after delay: Duration) async {
            try? await Task.sleep(for: delay)
            feed.finish()
        }
        return try await withThrowingTaskGroup(of: Void.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                for await addresses in found { feed.yield(addresses) }
                feed.finish()
            }
            group.addTask { await end(after: time) }
            var tried: Set<PeerAddress> = []
            var failure = failure
            for await addresses in queue {
                for address in addresses where tried.insert(address).inserted {
                    do { return (try await attempt(address), address) } catch { failure = error }
                    // The node itself answered: its other addresses would say the same.
                    if case ProtocolError.sessionRefused = failure { throw failure }
                    if case CommissioningError.wrongPasscode = failure {
                        // Another device can have the same short code, but it would have been heard by then.
                        group.addTask { await end(after: .seconds(3)) }
                        break
                    }
                }
            }
            try Task.checkCancellation()
            throw failure
        }
    }

    // MARK: Subscriptions

    /// Takes the reports that nodes send on their own.
    private func handle(_ message: Message, on exchange: Exchange) async {
        guard message.protocolID == ProtocolID.interactionModel,
            message.opcode == InteractionOpcode.reportData.rawValue,
            let session = await layer.session(exchange.session), case .node(let node, _, _) = session.peer,
            let first = try? ReportData(message.payload), let id = first.subscription
        else { return }
        guard let subscription = subscriptions[SubscriptionKey(node: node, id: id)] else {
            // The node drops a subscription nobody follows.
            try? await layer.sendStatus(.invalidSubscription, on: exchange)
            return
        }
        let client = InteractionClient(layer: layer, session: session.localID)
        if let report = try? await client.collectReports(exchange, first: first) {
            subscription.feed.yield(report)
        }
    }

    private func register(_ id: UInt32, of node: NodeID, _ subscription: Subscription) {
        subscriptions[SubscriptionKey(node: node, id: id)] = subscription
    }

    func setLimits(_ limits: PathLimits, of node: NodeID) { self.limits[node] = limits }

    /// Ends the waits of those that follow a node.
    func reconnect(_ node: NodeID) {
        for wait in waits.values where wait.node == node { wait.sleep.cancel() }
    }

    /// Keeps a subscription alive, opening another each time it is lost.
    func follow(
        _ followed: Followed, of target: MatterNode, from firstEvent: UInt64, minInterval: WholeSeconds,
        maxInterval: WholeSeconds, _ output: AsyncStream<NodeUpdate>.Continuation
    ) async {
        let node = target.id
        nextFollower += 1
        let follower = nextFollower
        var delay = Duration.seconds(1)
        var firstEvent = firstEvent
        func forward(_ report: InteractionClient.Report, isFirst: Bool = false) {
            let attributes = followed.wanted(report.attributes, isFirst: isFirst)
            let events = followed.wanted(report.events)
            if !attributes.isEmpty { output.yield(.reports(NodeReports(attributes))) }
            if !events.isEmpty { output.yield(.events(events)) }
            // After a reconnection, the node starts with the events that were missed.
            for case .success(let record) in report.events.map(\.result) {
                firstEvent = max(firstEvent, record.number &+ 1)
            }
        }
        while !Task.isCancelled, !isStopped {
            var session: UInt16?
            let (updates, feed) = AsyncStream.makeStream(of: InteractionClient.Report.self)
            do {
                let count = followed.attributes.count + followed.events.count
                let limit = count <= PathLimits.least.subscribe ? count : try await target.limits().subscribe
                let paths = followed.paths(atMost: limit)
                let read = ReadRequest(paths: paths.attributes, events: paths.events, firstEvent: firstEvent)
                let current = try await connect(to: node)
                session = current
                let (report, response) = try await InteractionClient(layer: layer, session: current).subscribe(
                    to: read, minInterval: minInterval.rawValue, maxInterval: maxInterval.rawValue,
                    register: { id in await self.register(id, of: node, Subscription(follower: follower, feed: feed)) })
                forward(report, isFirst: true)
                delay = .seconds(1)
                // Without news for longer than the node promised, it is gone.
                func watchdog() -> Task<Void, Never> {
                    Task {
                        do { try await Task.sleep(for: .seconds(Int(response.maxInterval)) + reportMargin) } catch {
                            return
                        }
                        feed.finish()
                    }
                }
                var timer = watchdog()
                for await report in updates {
                    timer.cancel()
                    timer = watchdog()
                    forward(report)
                }
                timer.cancel()
            } catch {
                // Tried again below.
            }
            subscriptions = subscriptions.filter { $0.value.follower != follower }
            if Task.isCancelled || isStopped { break }
            if let session { await drop(session, of: node) }
            let sleep = Task { [delay] in try await Task.sleep(for: delay) }
            waits[follower] = (node, sleep)
            output.yield(.unreachable(nextAttempt: .now + delay))
            await withTaskCancellationHandler {
                _ = await sleep.result
            } onCancel: {
                sleep.cancel()
            }
            waits[follower] = nil
            delay = min(delay * 2, .seconds(60))
        }
        output.finish()
    }

    // MARK: Commissioning

    /// Adds a device to the fabric, from the code printed on it.
    ///
    /// The device must be on the network already, over Ethernet for instance, or because another controller shares it.
    ///
    /// - Parameters:
    ///   - code: the content of the QR code (`MT:…`) or the digits of the manual code.
    ///   - address: where the device is. By default it is searched for.
    ///   - nodeID: its identifier on the fabric. Keep it to use the device later.
    ///   - attestation: how the device must prove that it is genuine.
    public func commission(
        code: String, at address: PeerAddress? = nil, as nodeID: NodeID = .random(), attestation: AttestationPolicy
    ) async throws(CommissioningError) -> MatterNode {
        let payload: SetupPayload
        do { payload = try SetupPayload(code: code) } catch { throw .invalidCode(error) }
        return try await commission(payload, at: address, as: nodeID, attestation: attestation)
    }

    /// Adds a device to the fabric.
    public func commission(
        _ payload: SetupPayload, at address: PeerAddress? = nil, as nodeID: NodeID = .random(),
        attestation: AttestationPolicy
    ) async throws(CommissioningError) -> MatterNode {
        guard nodeID.isOperational else { throw .invalidNodeID }
        guard !isStopped else { throw .notRunning }
        do {
            let session = try await openSession(with: payload, at: address)
            try await join(as: nodeID, over: session, attestation: attestation)
        } catch {
            throw isStopped ? .notRunning : CommissioningError(error)
        }
        return node(nodeID)
    }

    private func openSession(with payload: SetupPayload, at address: PeerAddress?) async throws -> UInt16 {
        let layer = layer
        if let address { return try await PASE.initiate(to: address, passcode: payload.passcode, on: layer) }
        do {
            return try await Self.firstSuccess(at: try await addresses(matching: payload)) { address in
                try await PASE.initiate(to: address, passcode: payload.passcode, on: layer)
            }.0
        } catch ProtocolError.notFound {
            throw CommissioningError.noDeviceFound
        }
    }

    private func join(as nodeID: NodeID, over session: UInt16, attestation: AttestationPolicy) async throws {
        var steps = Commissioning(client: InteractionClient(layer: layer, session: session))
        do {
            try await steps.join(authority, as: nodeID, policy: attestation)
            // The device finishes with a node of the fabric only. It is usually still at the same address.
            lastAddresses[nodeID] = await layer.address(of: .secure(session))
            let operational = InteractionClient(layer: layer, session: try await connect(to: nodeID))
            try Commissioning.check(
                try await operational.invoke(
                    CommandPath(endpoint: 0, cluster: GeneralCommissioning.id, command: 0x04), fields: .structure([]),
                    isTimed: false),
                step: .complete)
        } catch {
            // Undoes everything at once, instead of when the fail-safe expires.
            await steps.abandon()
            await layer.closeSession(session)
            lastAddresses[nodeID] = nil
            throw error
        }
        await layer.closeSession(session)
    }

    private func addresses(matching payload: SetupPayload) async throws -> AsyncStream<[PeerAddress]> {
        let nodes = try await discovery.commissionableNodes()
        let (stream, continuation) = AsyncStream.makeStream(of: [PeerAddress].self)
        let filter = Task {
            for await node in nodes where payload.matches(node) { continuation.yield(node.addresses) }
            continuation.finish()
        }
        continuation.onTermination = { _ in filter.cancel() }
        return stream
    }
}
