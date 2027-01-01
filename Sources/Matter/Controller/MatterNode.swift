/// What a subscription brings.
@nonexhaustive
public enum NodeUpdate: Hashable, Sendable {
    /// Every value at first and after each reconnection, then those that changed.
    case reports(NodeReports)
    /// The events the node remembers at first, then each new one. They are not repeated after a reconnection.
    case events([EventReport])
    /// The node doesn't answer. The controller tries again at this time: ``MatterNode/reconnect()`` tries now.
    case unreachable(nextAttempt: ContinuousClock.Instant)
}

/// A commissioned node, as its controller sees it.
///
/// Sessions open when needed. A read is tried again on a new session when the node doesn't answer, as after a restart.
/// A write or a command is not, since the node may have carried it out: it throws ``NodeError/noAnswer``, and the next
/// one opens a new session.
public struct MatterNode: Sendable {
    public let id: NodeID
    let controller: MatterController

    /// - Parameter changes: the node may be another after it, so that it isn't tried twice.
    private func use<T: Sendable>(
        changes: Bool = false, _ body: (InteractionClient) async throws -> T
    ) async throws(NodeError) -> T {
        var isSecondTry = false
        while true {
            let session: UInt16
            do { session = try await controller.connect(to: id) } catch { throw NodeError(error) }
            do {
                return try await body(InteractionClient(layer: controller.layer, session: session))
            } catch let error as ProtocolError where error == .timeout || error == .closed {
                await controller.drop(session, of: id)
                if await controller.isStopped { throw .notRunning }
                if changes || isSecondTry { throw NodeError(error, mayHaveActed: changes) }
                isSecondTry = true
            } catch { throw NodeError(error) }
        }
    }

    /// Reads an attribute.
    public nonisolated(nonsending) func read<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, endpoint: EndpointID
    ) async throws(NodeError) -> Value {
        let reports = try await read([AttributePath(attribute, endpoint: endpoint)])
        guard let report = reports.first else { throw .invalidResponse("missing attribute") }
        return try report.value()
    }

    /// Reads any number of attributes. A path without an endpoint, a cluster or an attribute reads all of them.
    public nonisolated(nonsending) func read(_ paths: [AttributePath]) async throws(NodeError) -> NodeReports {
        let size = paths.count <= PathLimits.least.read ? paths.count : try await limits().read
        var reports: [AttributeReport] = []
        for part in paths.parts(of: size) { reports += try await use { try await $0.read(Array(part)) } }
        return NodeReports(reports)
    }

    /// Reads the events a node remembers, oldest first. A path without an endpoint, a cluster or an event reads all of
    /// them.
    ///
    /// - Parameters:
    ///   - paths: what to read, as many as you like.
    ///   - first: the number of the first event wanted, such as the one after the last you have.
    public nonisolated(nonsending) func readEvents(
        _ paths: [EventPath], from first: UInt64 = 0
    ) async throws(NodeError) -> [EventReport] {
        let size = paths.count <= PathLimits.least.read ? paths.count : try await limits().read
        var reports: [EventReport] = []
        for part in paths.parts(of: size) {
            reports += try await use { try await $0.readEvents(Array(part), from: first) }
        }
        guard paths.count > size else { return reports }
        // Each part was in order.
        func number(_ report: EventReport) -> UInt64 { (try? report.result.get())?.number ?? 0 }
        return reports.sorted { number($0) < number($1) }
    }

    /// How many paths the node takes. It is asked once.
    func limits() async throws(NodeError) -> PathLimits {
        if let known = await controller.limits[id] { return known }
        let path = AttributePath(endpoint: 0, cluster: BasicInformation.id, attribute: 0x0013)
        let value: TLVValue? = try await use { try await $0.read([path]).first?.result.get() }
        let limits: PathLimits
        do { limits = try value.map(PathLimits.init) ?? .least } catch { throw NodeError(error) }
        await controller.setLimits(limits, of: id)
        return limits
    }

    /// Asks the node for its endpoints: what it is made of, when you don't know the product.
    public nonisolated(nonsending) func readEndpoints() async throws(NodeError) -> [NodeEndpoint] {
        var values: [AttributePath: TLVValue] = [:]
        for report in try await read(NodeEndpoint.paths) { values[report.path] = try? report.result.get() }
        return NodeEndpoint.all(in: values).endpoints
    }

    /// Writes an attribute.
    public nonisolated(nonsending) func write<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, _ value: Value, endpoint: EndpointID
    ) async throws(NodeError) {
        try await use(changes: true) {
            try await $0.write(value.tlv, to: AttributePath(attribute, endpoint: endpoint))
        }
    }

    /// Sends a command and returns its response.
    @discardableResult
    public nonisolated(nonsending) func invoke<Command: ClusterCommand>(
        _ command: Command, endpoint: EndpointID
    ) async throws(NodeError) -> Command.Response {
        try await use(changes: true) { try await $0.invoke(command, endpoint: endpoint) }
    }

    /// Sends a command the library has no type for. Returns the fields of its response, or `nil` when it has none.
    public nonisolated(nonsending) func invoke(
        _ path: CommandPath, fields: TLVValue, isTimed: Bool = false
    ) async throws(NodeError) -> TLVValue? {
        try await use(changes: true) { try await $0.invoke(path, fields: fields, isTimed: isTimed) }
    }

    /// Follows any number of attributes and events, through disconnections, until the stream is dropped or the controller
    /// stops.
    ///
    /// It is one subscription, whatever the number of paths. A node may keep three only for your fabric, so that a screen
    /// that shows many attributes should follow them together.
    ///
    /// - Parameters:
    ///   - paths: the attributes to follow. Without an endpoint, a cluster or an attribute, a path is for all of them.
    ///   - events: the events to follow.
    ///   - firstEvent: the number of the first event wanted, such as the one after the last you have.
    ///   - minInterval: how long the node may group changes, in whole seconds.
    ///   - maxInterval: the longest silence of a node that is alive, in whole seconds. A lost node is noticed after that.
    public func updates(
        of paths: [AttributePath], events: [EventPath] = [], from firstEvent: UInt64 = 0, minInterval: Duration = .zero,
        maxInterval: Duration = .seconds(60)
    ) -> AsyncStream<NodeUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: NodeUpdate.self)
        let task = Task { [controller] in
            await controller.follow(
                Followed(attributes: paths, events: events), of: self, from: firstEvent,
                minInterval: WholeSeconds(minInterval), maxInterval: WholeSeconds(maxInterval), continuation)
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Whether the node can be reached: now, then each time that changes. The stream ends with the controller.
    ///
    /// It is a subscription of its own. A node that loses its power says nothing: that is noticed after `interval`, and
    /// some seconds of grace.
    ///
    /// - Parameter interval: the longest silence of a node that is alive, in whole seconds. Shorter makes the node talk
    ///   more.
    public func presence(interval: Duration = .seconds(60)) -> AsyncStream<NodePresence> {
        let updates = updates(of: [.attribute(BasicInformation.vendorID, endpoint: 0)], maxInterval: interval)
        let (stream, continuation) = AsyncStream.makeStream(of: NodePresence.self)
        let task = Task {
            for await update in updates {
                switch update {
                case .reports: continuation.yield(.reachable)
                case .unreachable(let next): continuation.yield(.unreachable(nextAttempt: next))
                case .events: break
                }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Tries an unreachable node now, for all that follows it, instead of at the next attempt. Call it when the user asks,
    /// or when the network is back. It does nothing to a node that is reached.
    public func reconnect() async { await controller.reconnect(id) }

    /// Follows what the node is made of: its endpoints, then all of them again each time one of them changes, as when a
    /// lamp is added to a bridge. Throws a ``NodeError`` when the node refuses to tell them.
    public func endpoints() -> AsyncThrowingStream<[NodeEndpoint], any Error> {
        let updates = updates(of: NodeEndpoint.paths)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: [NodeEndpoint].self)
        let task = Task {
            do {
                var values: [AttributePath: TLVValue] = [:]
                var last: [NodeEndpoint] = []
                for await case .reports(let reports) in updates {
                    for report in reports { values[report.path] = try? report.result.get() }
                    var (endpoints, isWhole) = NodeEndpoint.all(in: values)
                    // A new endpoint may be listed before the node tells more of it.
                    if !isWhole { endpoints = try await readEndpoints() }
                    guard endpoints != last else { continue }
                    last = endpoints
                    continuation.yield(endpoints)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Follows one attribute: its value, then each new one. It stays silent while the node can't be reached: see
    /// ``presence(interval:)``. Throws a ``NodeError`` when the node refuses to tell it.
    public func values<C: Cluster, Value>(
        of attribute: Attribute<C, Value>, endpoint: EndpointID
    ) -> AsyncThrowingStream<Value, any Error> {
        let updates = updates(of: [AttributePath(attribute, endpoint: endpoint)])
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Value.self)
        let task = Task {
            do {
                for await case .reports(let reports) in updates {
                    for report in reports { continuation.yield(try report.value()) }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Follows one kind of event: those the node remembers, then each new one. Throws a
    /// ``NodeError`` when the node refuses to tell them.
    public func events<Event: ClusterEvent>(
        of event: Event.Type, endpoint: EndpointID
    ) -> AsyncThrowingStream<Event, any Error> {
        let updates = updates(of: [], events: [EventPath(event, endpoint: endpoint)])
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Event.self)
        let task = Task {
            do {
                for await case .events(let reports) in updates {
                    for report in reports {
                        switch report.result {
                        case .success(let record): continuation.yield(try record.value())
                        case .failure(let status): throw NodeError.refused(status, clusterCode: nil)
                        }
                    }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Lets another controller add the node to its own fabric too, with the one-time code returned.
    ///
    /// - Parameter duration: from 3 to 15 minutes.
    public nonisolated(nonsending) func openCommissioningWindow(
        for duration: Duration = .seconds(180)
    ) async throws(NodeError) -> SetupPayload {
        let passcode = Passcode.random()
        let discriminator = Discriminator.random()
        let verifier: PasscodeVerifier
        do { verifier = try PasscodeVerifier(passcode: passcode) } catch { throw NodeError(error) }
        let fields = TLVValue.fields([
            0: .uint(UInt64(clamping: duration.components.seconds)), 1: .bytes(verifier.serialized),
            2: discriminator.rawValue.tlv, 3: verifier.iterations.tlv, 4: .bytes(verifier.salt),
        ])
        _ = try await invoke(CommandPath(endpoint: 0, cluster: 0x003c, command: 0x00), fields: fields, isTimed: true)
        return SetupPayload(passcode: passcode, discriminator: discriminator)
    }

    /// Makes the node leave the fabric.
    public nonisolated(nonsending) func remove() async throws(NodeError) {
        let index = try await read(OperationalCredentials.currentFabricIndex, endpoint: 0)
        let response = try await invoke(
            CommandPath(endpoint: 0, cluster: 0x003e, command: 0x0a), fields: .fields([0: index.tlv]))
        let code: UInt8?
        do { code = try response?.field(0).unsigned() } catch { throw NodeError(error) }
        guard code == 0 else { throw .refused(.failure, clusterCode: code) }
    }
}

extension Array {
    /// The elements in order, `size` at a time.
    fileprivate func parts(of size: Int) -> [ArraySlice<Element>] {
        stride(from: 0, to: count, by: Swift.max(size, 1)).map { self[$0..<Swift.min($0 + size, count)] }
    }
}
