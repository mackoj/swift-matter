/// How fast a node answers, which paces retransmissions to it (section 4.13.1).
public struct SessionParameters: Hashable, Sendable {
    /// Between retransmissions to a node that may be asleep.
    public var idleInterval: Duration
    /// Between retransmissions to a node that was heard recently.
    public var activeInterval: Duration
    /// How long a node stays awake after it was last active.
    public var activeThreshold: Duration

    public init(
        idleInterval: Duration = .milliseconds(500), activeInterval: Duration = .milliseconds(300),
        activeThreshold: Duration = .seconds(4)
    ) {
        self.idleInterval = idleInterval
        self.activeInterval = activeInterval
        self.activeThreshold = activeThreshold
    }

    var tlv: TLVValue {
        .fields([
            1: idleInterval.wholeMilliseconds.tlv, 2: activeInterval.wholeMilliseconds.tlv,
            3: min(activeThreshold.wholeMilliseconds, 0xffff).tlv,
        ])
    }

    /// What a peer sent, with the defaults for what it left out.
    init(tlv: TLVValue?) throws(TLVError) {
        self.init()
        // An hour bounds what a hostile peer can make us wait for.
        if let value = tlv?[1] { idleInterval = .milliseconds(min(try value.unsigned(UInt32.self), 3_600_000)) }
        if let value = tlv?[2] { activeInterval = .milliseconds(min(try value.unsigned(UInt32.self), 3_600_000)) }
        if let value = tlv?[3] { activeThreshold = .milliseconds(try value.unsigned(UInt16.self)) }
    }
}

/// Tells new messages from repeated ones (section 4.6.5).
struct ReplayWindow: Hashable, Sendable {
    private var highest: UInt32?
    /// Bit n is set once `highest - 1 - n` was received.
    private var seen: UInt32 = 0

    /// Returns whether `counter` is new, and records it.
    ///
    /// - Parameters:
    ///   - isLenient: unencrypted counters restart with the sender, so one far behind counts as new.
    ///   - rollsOver: a group counter outlives its keys and starts again from zero, so that the half of the numbers
    ///     after the highest counts as new.
    mutating func accept(_ counter: UInt32, isLenient: Bool = false, rollsOver: Bool = false) -> Bool {
        guard let highest else {
            self.highest = counter
            return true
        }
        if rollsOver ? (1..<1 << 31).contains(counter &- highest) : counter > highest {
            let shift = counter &- highest
            seen = shift > 32 ? 0 : (shift == 32 ? 0 : seen << shift) | 1 << (shift - 1)
            self.highest = counter
            return true
        }
        if counter == highest { return false }
        let position = highest &- counter &- 1
        guard position < 32 else {
            guard isLenient else { return false }
            self.highest = counter
            seen = 0
            return true
        }
        defer { seen |= 1 << position }
        return seen >> position & 1 == 0
    }
}

/// The keys two nodes agreed on (sections 4.14.1.4 and 4.14.2.6).
struct SessionKeys: Hashable, Sendable {
    var initiatorToResponder: [UInt8]
    var responderToInitiator: [UInt8]
    /// Binds a device's attestation to the session.
    var attestationChallenge: [UInt8]

    /// - Parameter derived: 48 bytes of key material.
    init(derived: [UInt8]) {
        initiatorToResponder = Array(derived[0..<16])
        responderToInitiator = Array(derived[16..<32])
        attestationChallenge = Array(derived[32..<48])
    }
}

/// Who is at the other end of a secure session, or sent a message to a group.
enum SessionPeer: Hashable, Sendable {
    /// Someone who knows the setup code, during commissioning.
    case commissioning
    /// A node of a fabric, proved by its certificate.
    case node(NodeID, fabric: FabricIndex, authenticatedTags: [UInt32])
    /// Some member of a group: anyone who has the key can name any node as the sender.
    case group(GroupID, fabric: FabricIndex)
}

struct SecureSession: Sendable {
    let localID: UInt16
    let peerID: UInt16
    let peer: SessionPeer
    /// Zero for a session opened with a passcode.
    let localNode: NodeID
    let attestationChallenge: [UInt8]
    let sendCipher: AESCCM
    let receiveCipher: AESCCM
    var parameters: SessionParameters
    var address: PeerAddress
    var counter = UInt32.random(in: 1...0x0fff_ffff)
    var window = ReplayWindow()
    var lastHeard: ContinuousClock.Instant
    var lastUsed: ContinuousClock.Instant

    init(
        localID: UInt16, peerID: UInt16, peer: SessionPeer, localNode: NodeID, keys: SessionKeys, isInitiator: Bool,
        parameters: SessionParameters, address: PeerAddress
    ) {
        self.localID = localID
        self.peerID = peerID
        self.peer = peer
        self.localNode = localNode
        attestationChallenge = keys.attestationChallenge
        sendCipher = AESCCM(key: isInitiator ? keys.initiatorToResponder : keys.responderToInitiator)
        receiveCipher = AESCCM(key: isInitiator ? keys.responderToInitiator : keys.initiatorToResponder)
        self.parameters = parameters
        self.address = address
        lastHeard = .now
        lastUsed = .now
    }

    /// The node identifier that goes in the nonce of messages from the peer.
    private var peerNode: NodeID { if case .node(let id, _, _) = peer { id } else { 0 } }

    mutating func seal(_ message: Message) throws(MatterError) -> (bytes: [UInt8], counter: UInt32) {
        // A counter must never repeat under one key: a session ends instead (section 4.6.1.1).
        guard counter < .max else { throw .closed }
        counter += 1
        let header = MessageHeader(sessionID: peerID, counter: counter)
        do {
            let sealed = try sendCipher.seal(
                message.encoded, nonce: header.nonce(node: localNode), authenticating: header.encoded)
            return (header.encoded + sealed, counter)
        } catch {
            throw .protocolViolation("message too large")
        }
    }

    func open(_ payload: [UInt8], header: MessageHeader, headerBytes: [UInt8]) -> Message? {
        let nonce = header.nonce(node: peerNode)
        guard payload.count <= 0xffff,
            let plain = try? receiveCipher.open(payload, nonce: nonce, authenticating: headerBytes)
        else { return nil }
        return Message(plain)
    }
}
