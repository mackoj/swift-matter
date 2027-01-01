/// Where a node is reached: a numeric address and a UDP port.
public struct PeerAddress: Hashable, Sendable, CustomStringConvertible {
    /// An IPv4 or IPv6 address, with its interface when link-local, as in `fe80::1%en0`.
    public var host: String
    public var port: UInt16

    public init(host: String, port: UInt16 = 5540) {
        self.host = host
        self.port = port
    }

    public var description: String { host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)" }
}

/// One message on the network, and who sent it or receives it.
public struct Datagram: Hashable, Sendable {
    public var bytes: [UInt8]
    /// The sender of a received datagram, or the destination of one to send.
    public var address: PeerAddress

    public init(bytes: [UInt8], address: PeerAddress) {
        self.bytes = bytes
        self.address = address
    }
}

/// Carries datagrams, which may be lost, repeated or reordered. `MatterNIO` has one for UDP.
///
/// It belongs to the controller or the device that it is given to, which closes it in the end.
public protocol MatterTransport: Sendable {
    /// The port others can reach this node at.
    var localPort: UInt16 { get }
    /// What arrives. It is iterated once.
    var datagrams: AsyncStream<Datagram> { get }
    func send(_ datagram: Datagram) async throws
    /// Replaces the multicast addresses this node receives datagrams from, besides its own. They are for messages to
    /// groups, which come to port 5540.
    ///
    /// By default it does nothing: a device then never hears those messages.
    func listen(to multicastHosts: Set<String>) async throws
    /// Gives the port back, and ends ``datagrams``. Nothing is sent after it.
    func close() async
}

extension MatterTransport {
    public func listen(to multicastHosts: Set<String>) async throws {}
}

/// A node ready to be commissioned, as DNS-SD describes it.
public struct CommissionableNode: Hashable, Sendable {
    public var discriminator: Discriminator
    public var vendorID: VendorID?
    public var productID: ProductID?
    public var name: String?
    public var addresses: [PeerAddress]

    public init(
        discriminator: Discriminator, vendorID: VendorID? = nil, productID: ProductID? = nil, name: String? = nil,
        addresses: [PeerAddress]
    ) {
        self.discriminator = discriminator
        self.vendorID = vendorID
        self.productID = productID
        self.name = name
        self.addresses = addresses
    }
}

/// What a node says about itself on the local network (section 4.3).
@nonexhaustive
public enum MatterAdvertisement: Hashable, Sendable {
    /// Under `_matterc._udp`: the node waits for a commissioner.
    ///
    /// - Parameter isEnhanced: the window was opened by an administrator with a one-time passcode.
    case commissionable(
        discriminator: Discriminator, vendorID: VendorID, productID: ProductID, deviceType: DeviceTypeID?,
        name: String?,
        isEnhanced: Bool)
    /// Under `_matter._tcp`: the node is reachable on a fabric.
    case operational(compressedFabricID: UInt64, nodeID: NodeID)
}

/// Finds nodes and makes this one findable. `MatterNIO` has one for mDNS.
///
/// It belongs to the controller or the device that it is given to, which closes it in the end.
public protocol MatterDiscovery: Sendable {
    /// Replaces what this node advertises, at `port`.
    func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) async throws
    /// Nodes ready to be commissioned, as they are found, until the stream is dropped.
    func commissionableNodes() async throws -> AsyncStream<CommissionableNode>
    /// The addresses of a commissioned node, as they are found, until the stream is dropped.
    func addresses(of node: NodeID, compressedFabricID: UInt64) async throws -> AsyncStream<[PeerAddress]>
    /// Stops advertising and searching, and lets go of the network.
    func close() async
}
