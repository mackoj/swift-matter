@testable import Matter

/// Datagrams between nodes of one process, with losses and repeats on demand.
actor LoopbackNetwork {
    /// Decides what happens to each datagram, from its number.
    typealias Fault = @Sendable (Int) -> Delivery
    enum Delivery { case once, lost, twice }

    private var receivers: [PeerAddress: AsyncStream<Datagram>.Continuation] = [:]
    /// The multicast addresses each node listens to.
    private var memberships: [PeerAddress: Set<String>] = [:]
    private var count = 0
    private var fault: Fault = { _ in .once }
    private(set) var log: [Datagram] = []

    func setFault(_ fault: @escaping Fault) {
        self.fault = fault
        count = 0
    }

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

    func transport(port: UInt16) -> LoopbackTransport {
        let (stream, continuation) = AsyncStream.makeStream(of: Datagram.self)
        let address = PeerAddress(host: "::1", port: port)
        receivers[address] = continuation
        return LoopbackTransport(network: self, address: address, datagrams: stream)
    }

    fileprivate func deliver(_ datagram: Datagram, from source: PeerAddress) {
        count += 1
        log.append(datagram)
        let received = Datagram(bytes: datagram.bytes, address: source)
        let copies =
            switch fault(count) {
            case .lost: 0
            case .once: 1
            case .twice: 2
            }
        let destinations =
            receivers[datagram.address].map { [$0] }
            ?? memberships.filter { $0.value.contains(datagram.address.host) }.compactMap { receivers[$0.key] }
        for destination in destinations { for _ in 0..<copies { destination.yield(received) } }
    }

    fileprivate func listen(_ address: PeerAddress, to hosts: Set<String>) { memberships[address] = hosts }

    /// Sends a datagram again, as an eavesdropper could.
    func replay(_ datagram: Datagram) { deliver(datagram, from: PeerAddress(host: "::1", port: 9)) }
}

struct LoopbackTransport: MatterTransport {
    let network: LoopbackNetwork
    let address: PeerAddress
    let datagrams: AsyncStream<Datagram>
    var localPort: UInt16 { address.port }

    func send(_ datagram: Datagram) async throws { await network.deliver(datagram, from: address) }
    func listen(to multicastHosts: Set<String>) async { await network.listen(address, to: multicastHosts) }
}
