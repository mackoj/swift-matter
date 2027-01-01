public import Matter

/// A network inside one process, for tests: what its nodes send arrives at once, without a socket.
///
/// Make one for each test, and give each node a transport of its own and the ``discovery``, which they share:
///
/// ```swift
/// let network = InMemoryNetwork()
/// let controller = await MatterController(
///     authority: authority, transport: await network.transport(), discovery: network.discovery)
/// ```
public actor InMemoryNetwork {
    /// What happens to a datagram.
    @nonexhaustive
    public enum Delivery: Hashable, Sendable {
        case once
        case lost
        case twice
    }

    /// Finds the nodes that advertise themselves on this network.
    public nonisolated let discovery = InMemoryDiscovery()

    private var receivers: [PeerAddress: (id: Int, continuation: AsyncStream<Datagram>.Continuation)] = [:]
    private var nextReceiver = 0
    /// The multicast addresses each node listens to.
    private var memberships: [PeerAddress: Set<String>] = [:]
    private var delivery: @Sendable (Int) -> Delivery = { _ in .once }
    private var count = 0
    /// What was sent, even when it was lost.
    package var log: [Datagram] = []

    /// Creates a network that loses nothing.
    public init() {}

    /// Connects a node.
    ///
    /// - Parameter port: the node's, or the next free one. A node that takes the port of another replaces it, like a
    ///   device that restarts.
    public func transport(port: UInt16? = nil) -> InMemoryTransport {
        let free = (1...UInt16.max).first { receivers[PeerAddress(host: "::1", port: $0)] == nil }
        let address = PeerAddress(host: "::1", port: port ?? free ?? 1)
        let (stream, continuation) = AsyncStream.makeStream(of: Datagram.self)
        nextReceiver += 1
        receivers[address] = (nextReceiver, continuation)
        return InMemoryTransport(network: self, id: nextReceiver, address: address, datagrams: stream)
    }

    /// Makes the network lose or repeat what is sent from now on.
    ///
    /// Nodes send a message again until it is acknowledged, so that few losses only slow them down. With
    /// `{ _ in .lost }`, no node can reach another.
    ///
    /// - Parameter delivery: what happens to each datagram, from its number. The next one is number 1.
    public func setDelivery(_ delivery: @escaping @Sendable (Int) -> Delivery) {
        self.delivery = delivery
        count = 0
    }

    package func deliver(_ datagram: Datagram, from source: PeerAddress) {
        count += 1
        log.append(datagram)
        let received = Datagram(bytes: datagram.bytes, address: source)
        let copies =
            switch delivery(count) {
            case .lost: 0
            case .once: 1
            case .twice: 2
            }
        let destinations =
            receivers[datagram.address].map { [$0] }
            ?? memberships.filter { $0.value.contains(datagram.address.host) }.compactMap { receivers[$0.key] }
        for destination in destinations { for _ in 0..<copies { destination.continuation.yield(received) } }
    }

    fileprivate func listen(_ address: PeerAddress, to hosts: Set<String>) { memberships[address] = hosts }

    /// Disconnects a node, unless another has taken its port.
    fileprivate func close(_ id: Int, at address: PeerAddress) {
        guard let receiver = receivers[address], receiver.id == id else { return }
        receiver.continuation.finish()
        receivers[address] = nil
        memberships[address] = nil
    }
}

/// A node's place on an ``InMemoryNetwork``, from ``InMemoryNetwork/transport(port:)``.
public struct InMemoryTransport: MatterTransport {
    private let network: InMemoryNetwork
    private let id: Int
    /// Where the other nodes of the network reach this one.
    public let address: PeerAddress
    public let datagrams: AsyncStream<Datagram>
    public var localPort: UInt16 { address.port }

    fileprivate init(network: InMemoryNetwork, id: Int, address: PeerAddress, datagrams: AsyncStream<Datagram>) {
        self.network = network
        self.id = id
        self.address = address
        self.datagrams = datagrams
    }

    public nonisolated(nonsending) func send(_ datagram: Datagram) async throws {
        await network.deliver(datagram, from: address)
    }

    public nonisolated(nonsending) func listen(to multicastHosts: Set<String>) async throws {
        await network.listen(address, to: multicastHosts)
    }

    public nonisolated(nonsending) func close() async { await network.close(id, at: address) }
}
