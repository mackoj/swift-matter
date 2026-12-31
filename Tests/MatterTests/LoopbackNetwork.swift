import Matter

/// Datagrams between nodes of one process, with losses and repeats on demand.
actor LoopbackNetwork {
    /// Decides what happens to each datagram, from its number.
    typealias Fault = @Sendable (Int) -> Delivery
    enum Delivery { case once, lost, twice }

    private var receivers: [PeerAddress: AsyncStream<Datagram>.Continuation] = [:]
    private var count = 0
    private var fault: Fault = { _ in .once }
    private(set) var log: [Datagram] = []

    func setFault(_ fault: @escaping Fault) {
        self.fault = fault
        count = 0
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
        switch fault(count) {
        case .lost: break
        case .once: receivers[datagram.address]?.yield(received)
        case .twice:
            receivers[datagram.address]?.yield(received)
            receivers[datagram.address]?.yield(received)
        }
    }
}

struct LoopbackTransport: MatterTransport {
    let network: LoopbackNetwork
    let address: PeerAddress
    let datagrams: AsyncStream<Datagram>
    var localPort: UInt16 { address.port }

    func send(_ datagram: Datagram) async throws { await network.deliver(datagram, from: address) }
}
