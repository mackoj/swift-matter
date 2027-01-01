/// Adds Matter devices to a fabric and talks to them.
///
/// ```swift
/// let controller = MatterController(authority: authority, transport: transport, discovery: discovery)
/// await controller.start()
/// let light = try await controller.commission(code: "MT:…", attestation: policy)
/// try await light.invoke(OnOff.Toggle(), endpoint: 1)
/// ```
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
    private(set) var isStopped = false

    /// How late a report may be before the node is taken for lost.
    var reportMargin = Duration.seconds(10)

    /// How long to look for a node on the network.
    static let searchTimeout = Duration.seconds(45)

    public init(
        authority: FabricAuthority, transport: any MatterTransport, discovery: any MatterDiscovery,
        sessionParameters: SessionParameters = SessionParameters()
    ) {
        self.authority = authority
        self.discovery = discovery
        layer = MessageLayer(transport: transport, parameters: sessionParameters)
    }

    /// Starts receiving. Call it first.
    public func start() async {
        await layer.start { [weak self] exchange, message in await self?.handle(message, on: exchange) }
    }

    /// Closes every session and ends every subscription. The controller can't be started again.
    public func stop() async {
        isStopped = true
        for connection in connections.values { connection.cancel() }
        for subscription in subscriptions.values { subscription.feed.finish() }
        subscriptions = [:]
        await layer.stop()
    }

    /// A node already commissioned. Nothing is sent until it is used.
    public nonisolated func node(_ id: NodeID) -> MatterNode { MatterNode(id: id, controller: self) }

    /// The devices around that wait to be commissioned, until the stream is dropped.
    public func commissionableNodes() async throws -> AsyncStream<CommissionableNode> {
        try await discovery.commissionableNodes()
    }

    // MARK: Sessions

    /// A session with a commissioned node: the one already open, or a new one.
    func connect(to node: NodeID) async throws -> UInt16 {
        guard !isStopped else { throw MatterError.closed }
        if let session = sessions[node], await layer.isOpen(session) { return session }
        // Callers that arrive together share the attempt.
        if let connection = connections[node] { return try await connection.value }
        let connection = Task { try await openSession(to: node) }
        connections[node] = connection
        defer { connections[node] = nil }
        let session = try await connection.value
        sessions[node] = session
        return session
    }

    private func openSession(to node: NodeID) async throws -> UInt16 {
        let fabric = authority.fabric
        let layer = layer
        if let address = lastAddresses[node],
            let session = try? await CASE.initiate(to: node, at: address, fabric: fabric, on: layer)
        {
            return session
        }
        lastAddresses[node] = nil
        let found = try await discovery.addresses(of: node, compressedFabricID: fabric.compressedID)
        let (session, address) = try await Self.firstSuccess(at: found) { address in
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
        at found: AsyncStream<[PeerAddress]>,
        _ attempt: @escaping @Sendable (PeerAddress) async throws -> UInt16
    ) async throws -> (UInt16, PeerAddress) {
        try await withThrowingTaskGroup(of: (UInt16, PeerAddress)?.self) { group in
            group.addTask {
                var tried: Set<PeerAddress> = []
                var failure: any Error = MatterError.notFound
                for await addresses in found {
                    for address in addresses where tried.insert(address).inserted {
                        do { return (try await attempt(address), address) } catch { failure = error }
                        // The node itself answered: its other addresses would say the same.
                        if case MatterError.wrongPasscode = failure { break }
                        if case MatterError.sessionRefused = failure { throw failure }
                    }
                }
                throw failure
            }
            group.addTask {
                try await Task.sleep(for: searchTimeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let result = try await group.next(), let result else { throw MatterError.notFound }
            return result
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

    /// Keeps a subscription alive, opening another each time it is lost.
    func follow(
        _ read: ReadRequest, of node: NodeID, minInterval: UInt16, maxInterval: UInt16,
        _ output: AsyncStream<NodeUpdate>.Continuation
    ) async {
        nextFollower += 1
        let follower = nextFollower
        var delay = Duration.seconds(1)
        var read = read
        func forward(_ report: InteractionClient.Report) {
            if !report.attributes.isEmpty { output.yield(.reports(report.attributes)) }
            if !report.events.isEmpty { output.yield(.events(report.events)) }
            // After a reconnection, the node starts with the events that were missed.
            for case .success(let record) in report.events.map(\.result) {
                read.firstEvent = max(read.firstEvent, record.number &+ 1)
            }
        }
        while !Task.isCancelled, !isStopped {
            var session: UInt16?
            let (updates, feed) = AsyncStream.makeStream(of: InteractionClient.Report.self)
            do {
                let current = try await connect(to: node)
                session = current
                let (report, response) = try await InteractionClient(layer: layer, session: current).subscribe(
                    to: read, minInterval: minInterval, maxInterval: maxInterval,
                    register: { id in await self.register(id, of: node, Subscription(follower: follower, feed: feed)) })
                forward(report)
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
            output.yield(.unreachable)
            if let session { await drop(session, of: node) }
            do { try await Task.sleep(for: delay) } catch { break }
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
    ) async throws -> MatterNode {
        try await commission(SetupPayload(code: code), at: address, as: nodeID, attestation: attestation)
    }

    /// Adds a device to the fabric.
    public func commission(
        _ payload: SetupPayload, at address: PeerAddress? = nil, as nodeID: NodeID = .random(),
        attestation: AttestationPolicy
    ) async throws -> MatterNode {
        guard !isStopped else { throw MatterError.closed }
        let layer = layer
        let session: UInt16
        if let address {
            session = try await PASE.initiate(to: address, passcode: payload.passcode, on: layer)
        } else {
            session = try await Self.firstSuccess(at: try await addresses(matching: payload)) { address in
                try await PASE.initiate(to: address, passcode: payload.passcode, on: layer)
            }.0
        }
        var steps = Commissioning(client: InteractionClient(layer: layer, session: session))
        do {
            try await steps.join(authority, as: nodeID, policy: attestation)
            // The device finishes with a node of the fabric only. It is usually still at the same address.
            lastAddresses[nodeID] = await layer.address(of: .secure(session))
            let operational = InteractionClient(layer: layer, session: try await connect(to: nodeID))
            try Commissioning.check(
                try await operational.invoke(
                    CommandPath(endpoint: 0, cluster: 0x0030, command: 0x04), fields: .structure([]), isTimed: false),
                step: "CommissioningComplete")
        } catch {
            // Undoes everything at once, instead of when the fail-safe expires.
            await steps.abandon()
            await layer.closeSession(session)
            lastAddresses[nodeID] = nil
            throw error
        }
        await layer.closeSession(session)
        return node(nodeID)
    }

    private func addresses(matching payload: SetupPayload) async throws -> AsyncStream<[PeerAddress]> {
        let nodes = try await discovery.commissionableNodes()
        let (stream, continuation) = AsyncStream.makeStream(of: [PeerAddress].self)
        let filter = Task {
            for await node in nodes
            where payload.discriminator.matches(node.discriminator)
                && (payload.vendorID == 0 || node.vendorID == nil || node.vendorID == payload.vendorID)
                && (payload.productID == 0 || node.productID == nil || node.productID == payload.productID)
            { continuation.yield(node.addresses) }
            continuation.finish()
        }
        continuation.onTermination = { _ in filter.cancel() }
        return stream
    }
}
