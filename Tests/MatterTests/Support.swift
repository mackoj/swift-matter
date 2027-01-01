import MatterTesting

@testable import Matter

func hex(_ text: String) -> [UInt8] {
    let digits = text.utf8.compactMap { Character(UnicodeScalar($0)).hexDigitValue }
    return stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] << 4 | digits[$0 + 1]) }
}

extension InMemoryNetwork {
    /// The kinds of handshake messages sent since the last call, without acknowledgements and repeats.
    func handshake() -> [SecureChannelOpcode] {
        defer { log = [] }
        return log.reduce(into: []) { kinds, datagram in
            var reader = ByteReader(datagram.bytes)
            guard MessageHeader(&reader)?.sessionID == 0, let message = Message(Array(reader.rest)),
                let kind = SecureChannelOpcode(rawValue: message.opcode), kind != .standaloneAcknowledgement,
                !kinds.contains(kind)
            else { return }
            kinds.append(kind)
        }
    }

    /// Sends a datagram again, as an eavesdropper could.
    func replay(_ datagram: Datagram) { deliver(datagram, from: PeerAddress(host: "::1", port: 9)) }
}

/// Keeps devices and controllers alive as long as the test.
actor Keeper {
    private var kept: [any Actor] = []
    func keep(_ node: any Actor) { kept.append(node) }
}
