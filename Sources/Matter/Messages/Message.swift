/// The unencrypted start of a message (section 4.4.1).
struct MessageHeader: Hashable, Sendable {
    var sessionID: UInt16
    var securityFlags: UInt8 = 0
    var counter: UInt32
    var source: NodeID?
    var destination: Destination?

    enum Destination: Hashable, Sendable {
        case node(NodeID)
        case group(GroupID)
    }

    var encoded: [UInt8] {
        let (kind, name): (UInt8, [UInt8]) =
            switch destination {
            case nil: (0, [])
            case .node(let id): (1, id.rawValue.littleEndianBytes)
            case .group(let id): (2, id.rawValue.littleEndianBytes)
            }
        return [(source == nil ? 0 : 0x04) | kind] + sessionID.littleEndianBytes + [securityFlags]
            + counter.littleEndianBytes + (source?.rawValue.littleEndianBytes ?? []) + name
    }

    init(
        sessionID: UInt16, securityFlags: UInt8 = 0, counter: UInt32, source: NodeID? = nil,
        destination: Destination? = nil
    ) {
        self.sessionID = sessionID
        self.securityFlags = securityFlags
        self.counter = counter
        self.source = source
        self.destination = destination
    }

    /// Reads a header and leaves `reader` at the payload, or returns `nil` for a message this version can't read.
    init?(_ reader: inout ByteReader) {
        guard let flags = reader.read(UInt8.self), flags >> 4 == 0, let session = reader.read(UInt16.self),
            let security = reader.read(UInt8.self), let counter = reader.read(UInt32.self)
        else { return nil }
        sessionID = session
        securityFlags = security
        self.counter = counter
        if flags & 0x04 != 0 {
            guard let id = reader.read(UInt64.self) else { return nil }
            source = NodeID(rawValue: id)
        }
        switch flags & 0x03 {
        case 0: break
        case 1:
            guard let id = reader.read(UInt64.self) else { return nil }
            destination = .node(NodeID(rawValue: id))
        case 2:
            guard let id = reader.read(UInt16.self) else { return nil }
            destination = .group(GroupID(rawValue: id))
        default: return nil
        }
        if security & 0x20 != 0 {
            guard let count = reader.read(UInt16.self), reader.take(Int(count)) != nil else { return nil }
        }
    }
}

enum ProtocolID {
    static let secureChannel: UInt16 = 0
    static let interactionModel: UInt16 = 1
}

/// A protocol message: the encrypted part (section 4.4.3).
struct Message: Hashable, Sendable {
    var protocolID: UInt16
    var opcode: UInt8
    var exchangeID: UInt16
    /// The sender opened the exchange.
    var isFromInitiator: Bool
    var needsAcknowledgement: Bool
    /// The counter of a message received by the sender.
    var acknowledged: UInt32?
    var payload: [UInt8]

    var encoded: [UInt8] {
        let flags: UInt8 =
            (isFromInitiator ? 0x01 : 0) | (acknowledged == nil ? 0 : 0x02) | (needsAcknowledgement ? 0x04 : 0)
        return [flags, opcode] + exchangeID.littleEndianBytes + protocolID.littleEndianBytes
            + (acknowledged?.littleEndianBytes ?? []) + payload
    }

    init(
        protocolID: UInt16, opcode: UInt8, exchangeID: UInt16, isFromInitiator: Bool, needsAcknowledgement: Bool,
        acknowledged: UInt32?, payload: [UInt8]
    ) {
        self.protocolID = protocolID
        self.opcode = opcode
        self.exchangeID = exchangeID
        self.isFromInitiator = isFromInitiator
        self.needsAcknowledgement = needsAcknowledgement
        self.acknowledged = acknowledged
        self.payload = payload
    }

    init?(_ bytes: [UInt8]) {
        var reader = ByteReader(bytes)
        guard let flags = reader.read(UInt8.self), let opcode = reader.read(UInt8.self),
            let exchange = reader.read(UInt16.self), let protocolID = reader.read(UInt16.self),
            // A vendor's own protocol.
            flags & 0x10 == 0
        else { return nil }
        if flags & 0x02 != 0 {
            guard let counter = reader.read(UInt32.self) else { return nil }
            acknowledged = counter
        }
        if flags & 0x08 != 0 {
            guard let count = reader.read(UInt16.self), reader.take(Int(count)) != nil else { return nil }
        }
        self.protocolID = protocolID
        self.opcode = opcode
        exchangeID = exchange
        isFromInitiator = flags & 0x01 != 0
        needsAcknowledgement = flags & 0x04 != 0
        payload = Array(reader.rest)
    }

    func isSecureChannel(_ opcode: SecureChannelOpcode) -> Bool {
        protocolID == ProtocolID.secureChannel && self.opcode == opcode.rawValue
    }
}

enum SecureChannelOpcode: UInt8 {
    case standaloneAcknowledgement = 0x10
    case pbkdfParamRequest = 0x20
    case pbkdfParamResponse = 0x21
    case pake1 = 0x22
    case pake2 = 0x23
    case pake3 = 0x24
    case sigma1 = 0x30
    case sigma2 = 0x31
    case sigma3 = 0x32
    case sigma2Resume = 0x33
    case statusReport = 0x40
}

/// The end of a handshake, or of a session (section 4.11.1.3).
struct StatusReport: Hashable, Sendable {
    var generalCode: UInt16
    var protocolID: UInt32 = 0
    var code: UInt16

    static let established = StatusReport(generalCode: 0, code: 0)
    static let noSharedRoot = StatusReport(generalCode: 1, code: 1)
    static let invalidParameter = StatusReport(generalCode: 1, code: 2)
    static let closeSession = StatusReport(generalCode: 0, code: 3)
    static let busy = StatusReport(generalCode: 8, code: 4)

    var encoded: [UInt8] {
        // A busy responder says how long to wait, in milliseconds.
        generalCode.littleEndianBytes + protocolID.littleEndianBytes + code.littleEndianBytes
            + (self == .busy ? UInt16(500).littleEndianBytes : [])
    }

    init(generalCode: UInt16, code: UInt16) {
        self.generalCode = generalCode
        self.code = code
    }

    init?(_ bytes: [UInt8]) {
        var reader = ByteReader(bytes)
        guard let general = reader.read(UInt16.self), let id = reader.read(UInt32.self),
            let code = reader.read(UInt16.self)
        else { return nil }
        generalCode = general
        protocolID = id
        self.code = code
    }
}
