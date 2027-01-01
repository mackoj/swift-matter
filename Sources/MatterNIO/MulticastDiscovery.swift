import MDNS
import MDNSNIO
public import Matter

/// Finds Matter nodes with mDNS, and makes this one findable (section 4.3).
///
/// On iOS, tvOS and visionOS an app needs the `com.apple.developer.networking.multicast` entitlement.
public struct MulticastDiscovery: MatterDiscovery {
    private let dns: MulticastDNS
    /// Random, so that the names tell nothing about the device and don't clash.
    private let host = Self.randomName(digits: 12)
    private let instance = Self.randomName(digits: 16)

    static let commissionableType = "_matterc._udp"
    static let operationalType = "_matter._tcp"

    /// - Parameter interfaces: the network interfaces to use, such as `en0`. By default every one that carries a local
    ///   network.
    public init(interfaces: Set<String>? = nil) async throws {
        dns = try await MulticastDNS(interfaces: interfaces)
    }

    /// Stops advertising and closes the sockets.
    public nonisolated(nonsending) func shutdown() async { await dns.shutdown() }

    public nonisolated(nonsending) func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) async throws {
        await dns.advertise(advertisements.map { Self.service($0, instance: instance, host: host, port: port) })
    }

    public nonisolated(nonsending) func commissionableNodes() async throws -> AsyncStream<CommissionableNode> {
        // Nodes that advertise without an open window don't have this subtype.
        let found = await dns.browse(Self.commissionableType, subtype: "_CM")
        return Self.map(found) { Self.node($0.service.txt, addresses: Self.addresses($0)) }
    }

    public nonisolated(nonsending) func addresses(
        of node: NodeID, compressedFabricID: UInt64
    ) async throws -> AsyncStream<[PeerAddress]> {
        let name = Self.instanceName(of: node, compressedFabricID: compressedFabricID)
        return Self.map(await dns.resolve(instance: name, type: Self.operationalType)) {
            let addresses = Self.addresses($0)
            return addresses.isEmpty ? nil : addresses
        }
    }

    // MARK: Records

    static func service(_ advertisement: MatterAdvertisement, instance: String, host: String, port: UInt16) -> Service {
        switch advertisement {
        case .commissionable(let discriminator, let vendor, let product, let deviceType, let name, let isEnhanced):
            var subtypes = [
                "_L\(discriminator)", "_S\(discriminator.rawValue >> 8)", "_V\(vendor.rawValue)", "_CM",
            ]
            var txt = [
                ("D", "\(discriminator)"), ("VP", "\(vendor.rawValue)+\(product.rawValue)"),
                ("CM", isEnhanced ? "2" : "1"),
            ]
            if let deviceType {
                subtypes.append("_T\(deviceType.rawValue)")
                txt.append(("DT", "\(deviceType.rawValue)"))
            }
            if let name { txt.append(("DN", String(name.prefix(32)))) }
            return Service(
                instance: instance, type: commissionableType, subtypes: subtypes, host: host, port: port, txt: txt)
        case .operational(let fabric, let node):
            return Service(
                instance: instanceName(of: node, compressedFabricID: fabric), type: operationalType,
                subtypes: ["_I" + hex(fabric, digits: 16)], host: host, port: port)
        }
    }

    static func node(_ txt: [String: String], addresses: [PeerAddress]) -> CommissionableNode? {
        guard let discriminator = txt["D"].flatMap({ UInt16($0) }).flatMap({ try? Discriminator($0) }),
            !addresses.isEmpty
        else { return nil }
        let product = (txt["VP"] ?? "").split(separator: "+").map { UInt16($0) }
        return CommissionableNode(
            discriminator: discriminator, vendorID: product.first.flatMap { $0 }.map(VendorID.init(rawValue:)),
            productID: product.dropFirst().first.flatMap { $0 }.map(ProductID.init(rawValue:)), name: txt["DN"],
            addresses: addresses)
    }

    private static func addresses(_ found: MulticastDNS.ResolvedService) -> [PeerAddress] {
        found.addresses.map { PeerAddress(host: $0, port: found.service.port) }
    }

    static func instanceName(of node: NodeID, compressedFabricID: UInt64) -> String {
        hex(compressedFabricID, digits: 16) + "-" + hex(node.rawValue, digits: 16)
    }

    private static func hex(_ value: UInt64, digits: Int) -> String {
        let text = String(value, radix: 16, uppercase: true)
        return String(repeating: "0", count: max(0, digits - text.count)) + text
    }

    private static func randomName(digits: Int) -> String {
        hex(.random(in: 0 ... .max) >> (64 - 4 * UInt64(digits)), digits: digits)
    }

    private static func map<In: Sendable, Out: Sendable>(
        _ input: AsyncStream<In>, _ transform: @escaping @Sendable (In) -> Out?
    ) -> AsyncStream<Out> {
        let (output, continuation) = AsyncStream.makeStream(of: Out.self)
        let task = Task {
            for await value in input {
                if let value = transform(value) { continuation.yield(value) }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return output
    }
}
