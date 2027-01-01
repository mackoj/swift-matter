public import Matter

/// Finds the nodes of an ``InMemoryNetwork``, which has one: ``InMemoryNetwork/discovery``.
public actor InMemoryDiscovery: MatterDiscovery {
    /// What each node advertises, by port.
    private var advertisements: [UInt16: [MatterAdvertisement]] = [:]
    private var watchers: [Int: @Sendable ([UInt16: [MatterAdvertisement]]) -> Void] = [:]
    private var nextWatcher = 0

    init() {}

    package var all: [MatterAdvertisement] { advertisements.values.flatMap { $0 } }

    public func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) {
        self.advertisements[port] = advertisements
        for watcher in watchers.values { watcher(self.advertisements) }
    }

    public func commissionableNodes() -> AsyncStream<CommissionableNode> {
        watch { port, advertisements in
            advertisements.compactMap { advertisement in
                guard case .commissionable(let discriminator, let vendor, let product, _, let name, _) = advertisement
                else { return nil }
                return CommissionableNode(
                    discriminator: discriminator, vendorID: vendor, productID: product, name: name,
                    addresses: [PeerAddress(host: "::1", port: port)])
            }
        }
    }

    public func addresses(of node: NodeID, compressedFabricID: UInt64) -> AsyncStream<[PeerAddress]> {
        watch { port, advertisements in
            advertisements.contains(.operational(compressedFabricID: compressedFabricID, nodeID: node))
                ? [[PeerAddress(host: "::1", port: port)]] : []
        }
    }

    /// Does nothing: the other nodes of the network use it too.
    public func close() {}

    /// What `find` takes from the advertisements of each node, now and each time one of them changes.
    private func watch<Found: Sendable>(
        _ find: @escaping @Sendable (UInt16, [MatterAdvertisement]) -> [Found]
    ) -> AsyncStream<Found> {
        let (stream, continuation) = AsyncStream.makeStream(of: Found.self)
        let id = nextWatcher
        nextWatcher += 1
        let watcher: @Sendable ([UInt16: [MatterAdvertisement]]) -> Void = { all in
            for (port, advertisements) in all {
                for found in find(port, advertisements) { continuation.yield(found) }
            }
        }
        watchers[id] = watcher
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        watcher(advertisements)
        return stream
    }

    private func forget(_ id: Int) { watchers[id] = nil }
}
