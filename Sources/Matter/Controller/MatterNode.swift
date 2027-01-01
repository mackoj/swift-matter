/// What a subscription brings.
public enum NodeUpdate: Hashable, Sendable {
    /// Every value at first and after each reconnection, then those that changed.
    case reports([AttributeReport])
    /// The events the node remembers at first, then each new one. They are not repeated after a reconnection.
    case events([EventReport])
    /// The node stopped answering. The controller keeps trying.
    case unreachable
}

/// A commissioned node, as its controller sees it.
///
/// Sessions open when needed. A read is tried again on a new session when the node doesn't answer, as after a restart.
/// A write or a command is not, since the node may have carried it out: it throws ``MatterError/timeout``, and the next
/// one opens a new session.
public struct MatterNode: Sendable {
    public let id: NodeID
    let controller: MatterController

    private func use<T: Sendable>(
        retries: Bool, _ body: (InteractionClient) async throws -> T
    ) async throws -> T {
        let session = try await controller.connect(to: id)
        do {
            return try await body(InteractionClient(layer: controller.layer, session: session))
        } catch let error as MatterError where error == .timeout || error == .closed {
            await controller.drop(session, of: id)
            guard retries else { throw error }
            let next = try await controller.connect(to: id)
            return try await body(InteractionClient(layer: controller.layer, session: next))
        }
    }

    /// Reads an attribute.
    public nonisolated(nonsending) func read<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, endpoint: EndpointID
    ) async throws -> Value {
        let reports = try await read([AttributePath(attribute, endpoint: endpoint)])
        guard let report = reports.first else { throw MatterError.protocolViolation("missing attribute") }
        return try report.value()
    }

    /// Reads several attributes at once, nine paths at most to suit any node. The reports come in any order. A path without an endpoint, a cluster or an
    /// attribute reads all of them.
    public nonisolated(nonsending) func read(_ paths: [AttributePath]) async throws -> [AttributeReport] {
        try await use(retries: true) { try await $0.read(paths) }
    }

    /// Reads the events a node remembers, oldest first. A path without an endpoint, a cluster or an event reads all of
    /// them.
    ///
    /// - Parameters:
    ///   - paths: what to read, nine paths at most to suit any node.
    ///   - first: the number of the first event wanted, such as the one after the last you have.
    public nonisolated(nonsending) func readEvents(
        _ paths: [EventPath], from first: UInt64 = 0
    ) async throws -> [EventReport] {
        try await use(retries: true) { try await $0.readEvents(paths, from: first) }
    }

    /// Writes an attribute.
    public nonisolated(nonsending) func write<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, _ value: Value, endpoint: EndpointID
    ) async throws {
        try await use(retries: false) {
            try await $0.write(value.tlv, to: AttributePath(attribute, endpoint: endpoint))
        }
    }

    /// Sends a command and returns its response.
    @discardableResult
    public nonisolated(nonsending) func invoke<Command: ClusterCommand>(
        _ command: Command, endpoint: EndpointID
    ) async throws -> Command.Response {
        try await use(retries: false) { try await $0.invoke(command, endpoint: endpoint) }
    }

    /// Sends a command the library has no type for. Returns the fields of its response, or `nil` when it has none.
    public nonisolated(nonsending) func invoke(
        _ path: CommandPath, fields: TLVValue, isTimed: Bool = false
    ) async throws -> TLVValue? {
        try await use(retries: false) { try await $0.invoke(path, fields: fields, isTimed: isTimed) }
    }

    /// Follows attributes and events, through disconnections, until the stream is dropped or the controller stops.
    ///
    /// - Parameters:
    ///   - paths: the attributes to follow, three paths at most to suit any node, events included.
    ///   - events: the events to follow.
    ///   - firstEvent: the number of the first event wanted, such as the one after the last you have.
    ///   - minInterval: seconds during which the node groups changes.
    ///   - maxInterval: seconds within which the node shows that it is alive. A lost node is noticed after that.
    public func updates(
        of paths: [AttributePath], events: [EventPath] = [], from firstEvent: UInt64 = 0, minInterval: UInt16 = 0,
        maxInterval: UInt16 = 60
    ) -> AsyncStream<NodeUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: NodeUpdate.self)
        let task = Task { [controller, id] in
            await controller.follow(
                ReadRequest(paths: paths, events: events, firstEvent: firstEvent), of: id, minInterval: minInterval,
                maxInterval: maxInterval, continuation)
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Follows one attribute: its value, then each new one. Throws when the node refuses to tell it.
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

    /// Follows one kind of event: those the node remembers, then each new one. Throws when the node refuses to tell them.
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
                        case .failure(let status): throw MatterError.status(status, clusterCode: nil)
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
    ) async throws -> SetupPayload {
        var passcode: UInt32
        repeat { passcode = .random(in: 1...99_999_998) } while !SetupPayload.isValid(passcode: passcode)
        let discriminator = UInt16.random(in: 0..<4096)
        let verifier = try PasscodeVerifier(passcode: passcode)
        let fields = TLVValue.fields([
            0: .uint(UInt64(clamping: duration.components.seconds)), 1: .bytes(verifier.serialized),
            2: discriminator.tlv, 3: verifier.iterations.tlv, 4: .bytes(verifier.salt),
        ])
        _ = try await invoke(CommandPath(endpoint: 0, cluster: 0x003c, command: 0x00), fields: fields, isTimed: true)
        return try SetupPayload(passcode: passcode, discriminator: .long(discriminator))
    }

    /// Makes the node leave the fabric.
    public nonisolated(nonsending) func remove() async throws {
        let index = try await read(OperationalCredentials.currentFabricIndex, endpoint: 0)
        let response = try await invoke(
            CommandPath(endpoint: 0, cluster: 0x003e, command: 0x0a), fields: .fields([0: index.tlv]))
        try Commissioning.check(response, step: "RemoveFabric")
    }
}
