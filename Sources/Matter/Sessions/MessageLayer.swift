/// Names the session a message belongs to.
enum SessionKey: Hashable, Sendable {
    case secure(UInt16)
    /// Before a session exists, a random identifier of the initiator tells the exchanges apart (section 4.13.2.1).
    case unsecured(initiator: NodeID, isLocal: Bool)
}

/// A conversation: a request and all that follows (section 4.10).
struct Exchange: Hashable, Sendable {
    let session: SessionKey
    let id: UInt16
    let isInitiator: Bool
}

/// Sends and receives messages: finds their session, encrypts them, repeats them until they are acknowledged, and
/// hands each to the exchange that waits for it.
actor MessageLayer {
    typealias Handler = @Sendable (Exchange, Message) async -> Void

    private struct Waiter {
        var id: UInt64
        var continuation: CheckedContinuation<Message, any Error>
        var timer: Task<Void, Never>
    }

    private struct ExchangeState {
        var inbox: [Message] = []
        var waiter: Waiter?
        /// The received message to acknowledge, and the task that will if nothing else is sent.
        var owed: (counter: UInt32, timer: Task<Void, Never>)?
        /// The sent message that waits for an acknowledgement.
        var pending: (counter: UInt32, retransmission: Task<Void, Never>)?
        var failure: ProtocolError?
        var isClosing = false
        var endsSession = false
    }

    /// One of the keys this node shares with groups, and the groups it is in.
    struct GroupSession: Sendable {
        var fabric: FabricIndex
        var keySet: UInt16
        var key: GroupKey
        var groups: Set<GroupID>
    }

    /// A message to a group this node is in. Nothing answers it.
    struct GroupMessage: Sendable {
        var fabric: FabricIndex
        var group: GroupID
        var message: Message
    }

    /// Counters are followed for each key set, as the SDK does.
    private struct GroupSender: Hashable {
        var fabric: FabricIndex
        var keySet: UInt16
        var node: NodeID
    }

    private struct UnsecuredPeer {
        var address: PeerAddress
        var window = ReplayWindow()
        var lastHeard: ContinuousClock.Instant?
    }

    static let maximumTransmissions = 5
    private static let maximumSessions = 48
    /// More than sessions: a controller comes back to devices it closed the session of.
    static let maximumResumptions = 128
    private static let maximumUnsecuredExchanges = 16
    private static let maximumGroupSendersPerFabric = 16

    private let transport: any MatterTransport
    /// What this node tells its peers about itself.
    let parameters: SessionParameters
    private var sessions: [UInt16: SecureSession] = [:]
    private var reservedIDs: Set<UInt16> = []
    /// In memory only, the oldest first: after a restart, each peer starts with a full handshake.
    private(set) var resumptions: [Resumption] = []
    private var unsecured: [SessionKey: UnsecuredPeer] = [:]
    private var exchanges: [Exchange: ExchangeState] = [:]
    /// Whether something may still be sent for a conversation, such as an acknowledgement.
    var hasOpenExchanges: Bool { !exchanges.isEmpty }
    private var unsecuredCounter = UInt32.random(in: 1...0x0fff_ffff)
    private var nextExchangeID = UInt16.random(in: 0 ... .max)
    private var nextWaiter: UInt64 = 0
    private var handler: Handler?
    private var receiving: Task<Void, Never>?
    private var groupSessions: [GroupSession] = []
    private var groupSenders: [GroupSender: (window: ReplayWindow, lastHeard: ContinuousClock.Instant)] = [:]
    /// Group messages wait here for their turn: without answers, only their order tells which came last.
    private let groupMessages = AsyncStream.makeStream(of: GroupMessage.self, bufferingPolicy: .bufferingOldest(64))
    private var groupHandling: Task<Void, Never>?
    private var isStopped = false

    init(transport: any MatterTransport, parameters: SessionParameters) {
        self.transport = transport
        self.parameters = parameters
    }

    /// Starts receiving. `handler` is called with each exchange a peer opens, and `groupHandler` with each message to a
    /// group, one at a time.
    func start(
        handler: @escaping Handler, groupHandler: @escaping @Sendable (GroupMessage) async -> Void = { _ in }
    ) {
        guard receiving == nil, !isStopped else { return }
        self.handler = handler
        let messages = groupMessages.stream
        groupHandling = Task { for await message in messages { await groupHandler(message) } }
        let datagrams = transport.datagrams
        receiving = Task { [weak self] in
            for await datagram in datagrams { await self?.receive(datagram) }
        }
    }

    /// Closes every session, then the transport.
    func stop() async {
        guard !isStopped else { return }
        for id in Array(sessions.keys) { await closeSession(id) }
        isStopped = true
        receiving?.cancel()
        groupHandling?.cancel()
        handler = nil
        resumptions = []
        for exchange in Array(exchanges.keys) { remove(exchange, failure: .closed) }
        await transport.close()
    }

    // MARK: Sessions

    /// Picks an identifier for a session about to be negotiated.
    func reserveSessionID() -> UInt16 {
        while true {
            let id = UInt16.random(in: 1 ... .max)
            if sessions[id] == nil, reservedIDs.insert(id).inserted { return id }
        }
    }

    func release(sessionID: UInt16) { reservedIDs.remove(sessionID) }

    func add(_ session: SecureSession) async {
        if sessions.count >= Self.maximumSessions,
            let oldest = sessions.values.min(by: { $0.lastUsed < $1.lastUsed })?.localID
        {
            await closeSession(oldest)
        }
        reservedIDs.remove(session.localID)
        sessions[session.localID] = session
    }

    func session(_ key: SessionKey?) -> SecureSession? {
        guard case .secure(let id)? = key else { return nil }
        return sessions[id]
    }

    func isOpen(_ id: UInt16) -> Bool { sessions[id] != nil }

    /// Forgets the sessions that match, and tells their peers.
    func closeSessions(except kept: SessionKey? = nil, where matches: @Sendable (SessionPeer) -> Bool) async {
        for session in Array(sessions.values) where matches(session.peer) && kept != .secure(session.localID) {
            await closeSession(session.localID)
        }
    }

    func closeSession(_ id: UInt16) async {
        guard sessions[id] != nil else { return }
        let exchange = open(on: .secure(id))
        try? await send(
            exchange, protocolID: ProtocolID.secureChannel, opcode: SecureChannelOpcode.statusReport.rawValue,
            payload: StatusReport.closeSession.encoded, isReliable: false)
        forgetSession(id)
    }

    private func forgetSession(_ id: UInt16) {
        sessions[id] = nil
        for exchange in Array(exchanges.keys) where exchange.session == .secure(id) {
            remove(exchange, failure: .closed)
        }
    }

    /// Keeps what it takes to resume the last session with a node, in place of what was kept before.
    func remember(_ resumption: Resumption) {
        resumptions.removeAll { $0.node == resumption.node && $0.certificate == resumption.certificate }
        if resumptions.count >= Self.maximumResumptions { resumptions.removeFirst() }
        resumptions.append(resumption)
    }

    /// What was kept of the last session with a node, opened with `certificate`.
    func resumption(with node: NodeID, as certificate: MatterCertificate) -> Resumption? {
        resumptions.first { $0.node == node && $0.certificate == certificate }
    }

    /// Finds what a peer asks to resume, and forgets it: a request that is played again finds nothing.
    func takeResumption(id: [UInt8], random: [UInt8], proof: [UInt8]) -> Resumption? {
        // Without the proof, anyone who saw the identifier could make this node forget.
        guard let index = resumptions.firstIndex(where: { $0.id == id }),
            resumptions[index].isValid(proof, of: .request, random: random, id: id)
        else { return nil }
        return resumptions.remove(at: index)
    }

    func forget(_ resumption: Resumption) { resumptions.removeAll { $0.id == resumption.id } }

    /// Forgets the secrets shared within any other fabric, or under a certificate that was replaced.
    func keepResumptions(of fabrics: [Fabric]) {
        resumptions.removeAll { resumption in !fabrics.contains { $0.certificate == resumption.certificate } }
    }

    /// The address of the peer.
    func address(of key: SessionKey) -> PeerAddress? {
        switch key {
        case .secure(let id): sessions[id]?.address
        case .unsecured: unsecured[key]?.address
        }
    }

    // MARK: Exchanges

    func open(on session: SessionKey) -> Exchange {
        while true {
            nextExchangeID &+= 1
            let exchange = Exchange(session: session, id: nextExchangeID, isInitiator: true)
            if exchanges[exchange] == nil {
                exchanges[exchange] = ExchangeState()
                return exchange
            }
        }
    }

    /// Opens an exchange with a node there is no session with yet.
    func openUnsecured(to address: PeerAddress) -> Exchange {
        let key = SessionKey.unsecured(initiator: .random(), isLocal: true)
        unsecured[key] = UnsecuredPeer(address: address)
        return open(on: key)
    }

    /// Ends the exchange once its last message is acknowledged.
    func close(_ exchange: Exchange) async {
        guard exchanges[exchange] != nil else { return }
        exchanges[exchange]?.isClosing = true
        if let owed = exchanges[exchange]?.owed { await acknowledge(exchange, counter: owed.counter) }
        if exchanges[exchange]?.pending == nil { remove(exchange, failure: .closed) }
    }

    /// Forgets the session with the exchange, once the peer has the answer.
    func endSession(after exchange: Exchange) { exchanges[exchange]?.endsSession = true }

    private func remove(_ exchange: Exchange, failure: ProtocolError) {
        guard let state = exchanges.removeValue(forKey: exchange) else { return }
        if state.endsSession, case .secure(let id) = exchange.session { forgetSession(id) }
        state.owed?.timer.cancel()
        state.pending?.retransmission.cancel()
        state.waiter?.timer.cancel()
        state.waiter?.continuation.resume(throwing: failure)
        if case .unsecured = exchange.session, !exchanges.keys.contains(where: { $0.session == exchange.session }) {
            unsecured[exchange.session] = nil
        }
    }

    /// Sends a message and returns. A reliable one is repeated until the peer acknowledges it; when it never does, the
    /// next ``receive(_:timeout:)`` fails.
    func send(
        _ exchange: Exchange, protocolID: UInt16, opcode: UInt8, payload: [UInt8], isReliable: Bool = true
    ) async throws {
        guard let state = exchanges[exchange] else { throw ProtocolError.closed }
        if let failure = state.failure { throw failure }
        state.owed?.timer.cancel()
        exchanges[exchange]?.owed = nil
        state.pending?.retransmission.cancel()
        let message = Message(
            protocolID: protocolID, opcode: opcode, exchangeID: exchange.id, isFromInitiator: exchange.isInitiator,
            needsAcknowledgement: isReliable, acknowledged: state.owed?.counter, payload: payload)
        let (bytes, counter) = try seal(message, on: exchange.session)
        if isReliable {
            let retransmission = Task { [weak self] in
                for attempt in 1...Self.maximumTransmissions {
                    guard let delay = await self?.backoff(attempt: attempt, session: exchange.session) else { return }
                    do { try await Task.sleep(for: delay) } catch { return }
                    guard attempt < Self.maximumTransmissions else { break }
                    await self?.transmit(bytes, on: exchange.session)
                }
                await self?.giveUp(exchange, counter: counter)
            }
            exchanges[exchange]?.pending = (counter, retransmission)
        }
        await transmit(bytes, on: exchange.session)
    }

    /// The next message of the exchange.
    func receive(_ exchange: Exchange, timeout: Duration) async throws -> Message {
        guard var state = exchanges[exchange] else { throw ProtocolError.closed }
        // Only this library receives, one message at a time: a second wait would take the first one's place.
        assert(state.waiter == nil, "one receive at a time")
        if !state.inbox.isEmpty {
            let message = state.inbox.removeFirst()
            exchanges[exchange] = state
            return message
        }
        if let failure = state.failure { throw failure }
        nextWaiter += 1
        let id = nextWaiter
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timer = Task { [weak self] in
                    do { try await Task.sleep(for: timeout) } catch { return }
                    await self?.endWait(exchange, id: id, error: ProtocolError.timeout)
                }
                exchanges[exchange]?.waiter = Waiter(id: id, continuation: continuation, timer: timer)
                if Task.isCancelled { endWait(exchange, id: id, error: CancellationError()) }
            }
        } onCancel: {
            Task { await self.endWait(exchange, id: id, error: CancellationError()) }
        }
    }

    private func endWait(_ exchange: Exchange, id: UInt64, error: any Error) {
        guard let waiter = exchanges[exchange]?.waiter, waiter.id == id else { return }
        exchanges[exchange]?.waiter = nil
        waiter.timer.cancel()
        waiter.continuation.resume(throwing: error)
    }

    // MARK: Reliability

    /// The wait after transmission `attempt` (section 4.12.2.1).
    private func backoff(attempt: Int, session: SessionKey) -> Duration? {
        let peer: SessionParameters
        let lastHeard: ContinuousClock.Instant?
        switch session {
        case .secure(let id):
            guard let session = sessions[id] else { return nil }
            peer = session.parameters
            lastHeard = session.lastHeard
        case .unsecured:
            guard let state = unsecured[session] else { return nil }
            peer = SessionParameters()
            lastHeard = state.lastHeard
        }
        let isActive = lastHeard.map { .now - $0 < peer.activeThreshold } ?? false
        var interval = (isActive ? peer.activeInterval : peer.idleInterval) * 1.1
        for _ in 1..<max(attempt, 1) { interval = interval * 1.6 }
        return interval * Double.random(in: 1...1.25)
    }

    private func giveUp(_ exchange: Exchange, counter: UInt32) {
        guard let state = exchanges[exchange], state.pending?.counter == counter else { return }
        if state.isClosing {
            remove(exchange, failure: .timeout)
        } else {
            exchanges[exchange]?.pending = nil
            exchanges[exchange]?.failure = .timeout
            if let waiter = state.waiter { endWait(exchange, id: waiter.id, error: ProtocolError.timeout) }
        }
    }

    private func acknowledge(_ exchange: Exchange, counter: UInt32) async {
        if let owed = exchanges[exchange]?.owed, owed.counter == counter {
            owed.timer.cancel()
            exchanges[exchange]?.owed = nil
        }
        let message = Message(
            protocolID: ProtocolID.secureChannel, opcode: SecureChannelOpcode.standaloneAcknowledgement.rawValue,
            exchangeID: exchange.id, isFromInitiator: exchange.isInitiator, needsAcknowledgement: false,
            acknowledged: counter, payload: [])
        guard let (bytes, _) = try? seal(message, on: exchange.session) else { return }
        await transmit(bytes, on: exchange.session)
    }

    // MARK: Datagrams

    private func seal(_ message: Message, on key: SessionKey) throws(ProtocolError) -> (bytes: [UInt8], counter: UInt32)
    {
        switch key {
        case .secure(let id):
            guard var session = sessions[id] else { throw .closed }
            defer { sessions[id] = session }
            session.lastUsed = .now
            return try session.seal(message)
        case .unsecured(let initiator, let isLocal):
            unsecuredCounter &+= 1
            let header = MessageHeader(
                sessionID: 0, counter: unsecuredCounter, source: isLocal ? initiator : nil,
                destination: isLocal ? nil : .node(initiator))
            return (header.encoded + message.encoded, unsecuredCounter)
        }
    }

    private func transmit(_ bytes: [UInt8], on key: SessionKey) async {
        guard let address = address(of: key) else { return }
        // A datagram that can't be sent is a lost one: the retransmission or the timeout deals with it.
        try? await transport.send(Datagram(bytes: bytes, address: address))
    }

    private func receive(_ datagram: Datagram) async {
        guard !isStopped else { return }
        if let session = GroupKey.sessionID(of: datagram.bytes) {
            return receiveGroup(datagram.bytes, session: session)
        }
        var reader = ByteReader(datagram.bytes)
        // Privacy, 0x80, hides the header with a key no unicast session of version 1 uses.
        guard let header = MessageHeader(&reader), header.securityFlags & 0x80 == 0 else { return }
        let headerBytes = Array(datagram.bytes.dropLast(reader.rest.count))
        let payload = Array(reader.rest)

        let key: SessionKey
        let message: Message
        let isNew: Bool
        if header.sessionID == 0 {
            guard let parsed = Message(payload), parsed.protocolID == ProtocolID.secureChannel else { return }
            // The initiator names itself, and the responder repeats that name.
            if parsed.isFromInitiator, let source = header.source {
                key = .unsecured(initiator: source, isLocal: false)
            } else if !parsed.isFromInitiator, case .node(let destination)? = header.destination {
                key = .unsecured(initiator: destination, isLocal: true)
            } else {
                return
            }
            var peer: UnsecuredPeer
            if let known = unsecured[key] {
                peer = known
            } else {
                guard parsed.isFromInitiator, parsed.opcode != SecureChannelOpcode.standaloneAcknowledgement.rawValue,
                    unsecured.count < Self.maximumUnsecuredExchanges
                else { return }
                peer = UnsecuredPeer(address: datagram.address)
            }
            isNew = peer.window.accept(header.counter, isLenient: true)
            peer.lastHeard = .now
            unsecured[key] = peer
            message = parsed
        } else {
            key = .secure(header.sessionID)
            guard var session = sessions[header.sessionID],
                let opened = session.open(payload, header: header, headerBytes: headerBytes)
            else { return }
            isNew = session.window.accept(header.counter)
            session.lastHeard = .now
            session.lastUsed = .now
            // Only a new, authentic message can move the session to another address.
            if isNew { session.address = datagram.address }
            sessions[header.sessionID] = session
            message = opened
        }
        await deliver(message, counter: header.counter, isNew: isNew, on: key)
    }

    private func deliver(_ message: Message, counter: UInt32, isNew: Bool, on key: SessionKey) async {
        let exchange = Exchange(session: key, id: message.exchangeID, isInitiator: !message.isFromInitiator)
        if let acknowledged = message.acknowledged, let pending = exchanges[exchange]?.pending,
            pending.counter == acknowledged
        {
            pending.retransmission.cancel()
            exchanges[exchange]?.pending = nil
            if exchanges[exchange]?.isClosing == true { remove(exchange, failure: .closed) }
        }
        if message.isSecureChannel(.standaloneAcknowledgement) { return }

        guard isNew else {
            // The peer missed our acknowledgement.
            if message.needsAcknowledgement { await acknowledge(exchange, counter: counter) }
            return
        }
        if case .secure(let id) = key, message.isSecureChannel(.statusReport),
            StatusReport(message.payload)?.code == StatusReport.closeSession.code
        {
            forgetSession(id)
            return
        }

        let isKnown = exchanges[exchange].map { !$0.isClosing } ?? false
        guard isKnown || (message.isFromInitiator && exchanges[exchange] == nil && handler != nil) else {
            if message.needsAcknowledgement { await acknowledge(exchange, counter: counter) }
            return
        }
        if !isKnown { exchanges[exchange] = ExchangeState() }
        if message.needsAcknowledgement {
            exchanges[exchange]?.owed?.timer.cancel()
            // An answer usually carries the acknowledgement; without one it goes alone after 200 ms.
            let timer = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                await self?.acknowledge(exchange, counter: counter)
            }
            exchanges[exchange]?.owed = (counter, timer)
        }
        if !isKnown, let handler {
            Task {
                await handler(exchange, message)
                await self.close(exchange)
            }
        } else if let waiter = exchanges[exchange]?.waiter {
            exchanges[exchange]?.waiter = nil
            waiter.timer.cancel()
            waiter.continuation.resume(returning: message)
        } else {
            exchanges[exchange]?.inbox.append(message)
        }
    }
}

// MARK: Groups

extension MessageLayer {
    /// Replaces the groups this node listens to.
    func setGroups(_ sessions: [GroupSession]) {
        // A sender starts afresh only once none of the keys it was heard with is left: until then, its old messages
        // could be played again.
        let old = groupSessions
        groupSenders = groupSenders.filter { sender, _ in
            func keys(_ sessions: [GroupSession]) -> Set<UInt16> {
                Set(sessions.filter { $0.fabric == sender.fabric && $0.keySet == sender.keySet }.map(\.key.sessionID))
            }
            return !keys(old).isDisjoint(with: keys(sessions))
        }
        groupSessions = sessions
    }

    func listen(to multicastHosts: Set<String>) async throws { try await transport.listen(to: multicastHosts) }

    private func receiveGroup(_ bytes: [UInt8], session id: UInt16) {
        for session in groupSessions where session.key.sessionID == id {
            guard let (group, source, counter, message) = session.key.open(bytes), session.groups.contains(group)
            else { continue }
            // Nobody acknowledges a message to a group.
            guard message.isFromInitiator, !message.needsAcknowledgement else { return }
            let sender = GroupSender(fabric: session.fabric, keySet: session.keySet, node: source)
            if groupSenders[sender] == nil {
                // Only a holder of the key gets here, and one fabric can't make another's senders forgotten.
                let others = groupSenders.filter { $0.key.fabric == session.fabric }
                if others.count >= Self.maximumGroupSendersPerFabric,
                    let oldest = others.min(by: { $0.value.lastHeard < $1.value.lastHeard })?.key
                {
                    groupSenders[oldest] = nil
                }
            }
            // The first counter is trusted.
            guard groupSenders[sender, default: (ReplayWindow(), .now)].window.accept(counter, rollsOver: true) else {
                return
            }
            groupSenders[sender]?.lastHeard = .now
            groupMessages.continuation.yield(
                GroupMessage(fabric: session.fabric, group: group, message: message))
            return
        }
    }

    /// Sends a message that a group protects, once.
    func send(_ bytes: [UInt8], to address: PeerAddress) async throws {
        try await transport.send(Datagram(bytes: bytes, address: address))
    }

    func makeExchangeID() -> UInt16 {
        nextExchangeID &+= 1
        return nextExchangeID
    }
}

extension MessageLayer {
    func send(_ exchange: Exchange, _ opcode: SecureChannelOpcode, _ payload: [UInt8]) async throws {
        try await send(
            exchange, protocolID: ProtocolID.secureChannel, opcode: opcode.rawValue, payload: payload)
    }

    /// Waits for one handshake message. A status report instead of it ends the handshake.
    func expect(_ exchange: Exchange, _ opcode: SecureChannelOpcode, timeout: Duration) async throws -> [UInt8] {
        try await expect(exchange, anyOf: [opcode], timeout: timeout).payload
    }

    func expect(
        _ exchange: Exchange, anyOf opcodes: [SecureChannelOpcode], timeout: Duration
    ) async throws -> Message {
        let message = try await receive(exchange, timeout: timeout)
        if opcodes.contains(where: message.isSecureChannel) { return message }
        if message.isSecureChannel(.statusReport), let report = StatusReport(message.payload) {
            throw ProtocolError.sessionRefused(code: report.code)
        }
        throw ProtocolError.violation("unexpected handshake message")
    }
}
