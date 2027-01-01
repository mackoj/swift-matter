/// Protects the messages to groups: what nodes make of an epoch key they share (section 4.17.2).
struct GroupKey: Sendable {
    /// Tells receivers which keys to try. Two keys may share it.
    let sessionID: UInt16
    private let cipher: AESCCM
    private let privacyCipher: AESCCM

    static func operationalKey(epochKey: [UInt8], compressedFabricID: UInt64) -> [UInt8] {
        MatterCrypto.hkdf(epochKey, salt: compressedFabricID.bigEndianBytes, info: "GroupKey v1.0", count: 16)
    }

    static func sessionID(operationalKey: [UInt8]) -> UInt16 {
        UInt16(bigEndian: MatterCrypto.hkdf(operationalKey, salt: [], info: "GroupKeyHash", count: 2))
    }

    /// Hides who talks to which group.
    static func privacyKey(operationalKey: [UInt8]) -> [UInt8] {
        MatterCrypto.hkdf(operationalKey, salt: [], info: "PrivacyKey", count: 16)
    }

    init(epochKey: [UInt8], compressedFabricID: UInt64) {
        let key = Self.operationalKey(epochKey: epochKey, compressedFabricID: compressedFabricID)
        sessionID = Self.sessionID(operationalKey: key)
        cipher = AESCCM(key: key)
        privacyCipher = AESCCM(key: Self.privacyKey(operationalKey: key))
    }

    private static let groupSession: UInt8 = 0x01
    private static let hasPrivacy: UInt8 = 0x80
    /// The counter, the source and the group, when the header has both.
    private static let hiddenFields = 4..<18

    /// The session a datagram to a group names, or `nil` when it is for a node.
    static func sessionID(of datagram: [UInt8]) -> UInt16? {
        guard datagram.count >= 4, datagram[3] & 0x03 != 0 else { return nil }
        return UInt16(littleEndian: datagram[1...2])
    }

    func seal(
        _ message: Message, from source: NodeID, to group: GroupID, counter: UInt32, hidesHeader: Bool = true
    ) throws(MatterError) -> [UInt8] {
        let header = MessageHeader(
            sessionID: sessionID, securityFlags: Self.groupSession | (hidesHeader ? Self.hasPrivacy : 0),
            counter: counter, source: source, destination: .group(group))
        do {
            let sealed = try cipher.seal(
                message.encoded, nonce: header.nonce(node: source), authenticating: header.encoded)
            return hidesHeader ? try masked(header.encoded + sealed) : header.encoded + sealed
        } catch {
            throw .protocolViolation("message too large")
        }
    }

    /// Returns `nil` for what is not a message to a group under this key.
    func open(_ datagram: [UInt8]) -> (group: GroupID, source: NodeID, counter: UInt32, message: Message)? {
        // The source and the group are mandatory.
        guard datagram.count >= Self.hiddenFields.upperBound + AESCCM.tagCount, datagram.count <= 0xffff,
            datagram[0] & 0x07 == 0x06
        else { return nil }
        guard let bytes = datagram[3] & Self.hasPrivacy == 0 ? datagram : try? masked(datagram) else { return nil }
        var reader = ByteReader(bytes)
        // A control message, 0x40, synchronizes counters, which the trust-first policy does without.
        guard let header = MessageHeader(&reader), header.securityFlags & 0x43 == Self.groupSession,
            let source = header.source, case .group(let group)? = header.destination,
            let plain = try? cipher.open(
                Array(reader.rest), nonce: header.nonce(node: source),
                authenticating: Array(bytes.dropLast(reader.rest.count))),
            let message = Message(plain)
        else { return nil }
        return (group, source, header.counter, message)
    }

    /// Hides the fields, or reveals them: it is the same operation.
    private func masked(_ datagram: [UInt8]) throws -> [UInt8] {
        // The nonce takes the end of the message's authentication tag.
        let nonce = Array(datagram[1...2].reversed()) + datagram.suffix(11)
        let fields = try privacyCipher.maskingHeader(Array(datagram[Self.hiddenFields]), nonce: nonce)
        return datagram[..<Self.hiddenFields.lowerBound] + fields + datagram[Self.hiddenFields.upperBound...]
    }
}

extension MessageHeader {
    /// - Parameter node: the sender.
    func nonce(node: NodeID) -> [UInt8] {
        [securityFlags] + counter.littleEndianBytes + node.rawValue.littleEndianBytes
    }
}
