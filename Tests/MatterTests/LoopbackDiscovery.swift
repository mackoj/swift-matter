import Matter

/// The advertisements of nodes in one process.
actor LoopbackDirectory {
    private var advertisements: [UInt16: [MatterAdvertisement]] = [:]
    private var watchers: [Int: @Sendable ([UInt16: [MatterAdvertisement]]) -> Void] = [:]
    private var count = 0
    private var kept: [any Sendable] = []

    /// Keeps a device alive as long as the home.
    func keep(_ value: any Sendable) { kept.append(value) }

    func advertise(_ new: [MatterAdvertisement], port: UInt16) {
        advertisements[port] = new
        for watcher in watchers.values { watcher(advertisements) }
    }

    func watch(_ watcher: @escaping @Sendable ([UInt16: [MatterAdvertisement]]) -> Void) {
        count += 1
        watchers[count] = watcher
        watcher(advertisements)
    }

    func all() -> [MatterAdvertisement] { advertisements.values.flatMap { $0 } }
}

struct LoopbackDiscovery: MatterDiscovery {
    let directory: LoopbackDirectory

    func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) async throws {
        await directory.advertise(advertisements, port: port)
    }

    func commissionableNodes() async throws -> AsyncStream<CommissionableNode> {
        let (stream, continuation) = AsyncStream.makeStream(of: CommissionableNode.self)
        await directory.watch { all in
            for (port, advertisements) in all {
                for case .commissionable(let discriminator, let vendor, let product, _, let name, _) in advertisements {
                    continuation.yield(
                        CommissionableNode(
                            discriminator: discriminator, vendorID: vendor, productID: product, name: name,
                            addresses: [PeerAddress(host: "::1", port: port)]))
                }
            }
        }
        return stream
    }

    func addresses(of node: NodeID, compressedFabricID: UInt64) async throws -> AsyncStream<[PeerAddress]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [PeerAddress].self)
        await directory.watch { all in
            for (port, advertisements) in all
            where advertisements.contains(.operational(compressedFabricID: compressedFabricID, nodeID: node)) {
                continuation.yield([PeerAddress(host: "::1", port: port)])
            }
        }
        return stream
    }
}

actor MemoryStorage: MatterStorage {
    private(set) var bytes: [UInt8]?
    func load() -> [UInt8]? { bytes }
    func save(_ bytes: [UInt8]) { self.bytes = bytes }
}
