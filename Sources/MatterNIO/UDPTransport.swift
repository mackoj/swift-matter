public import Matter
import NIOCore
import NIOPosix

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// Matter messages over UDP, both IPv6 and IPv4.
public struct UDPTransport: MatterTransport {
    public let localPort: UInt16
    public let datagrams: AsyncStream<Datagram>
    private let channel: any Channel
    private let isIPv6: Bool
    private let memberships: Memberships

    /// The port devices use.
    public static let matterPort: UInt16 = 5540

    /// Opens a socket.
    ///
    /// - Parameter port: ``matterPort`` for a device. Zero lets the system pick one, which suits a controller.
    public init(port: UInt16 = 0) async throws {
        let (stream, continuation) = AsyncStream.makeStream(of: Datagram.self, bufferingPolicy: .bufferingOldest(1024))
        let bootstrap = DatagramBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.addHandler(DatagramHandler(continuation: continuation))
                }
            }
        let channel: any Channel
        var isIPv6 = true
        do {
            // Takes IPv4 too, as `::ffff:a.b.c.d`.
            channel =
                try await bootstrap
                .channelOption(ChannelOptions.Types.SocketOption(level: .ipv6, name: .ipv6_v6only), value: 0)
                .bind(to: try SocketAddress(ipAddress: "::", port: Int(port))).get()
        } catch let error as IOError where error.errnoCode == EAFNOSUPPORT || error.errnoCode == EADDRNOTAVAIL {
            // The host has no IPv6.
            channel = try await bootstrap.bind(to: try SocketAddress(ipAddress: "0.0.0.0", port: Int(port))).get()
            isIPv6 = false
        }
        // As far as the SDK's: routers that carry multicast may pass it on.
        if isIPv6 { try await (channel as? any SocketOptionProvider)?.setIPv6MulticastHops(64).get() }
        self.channel = channel
        self.isIPv6 = isIPv6
        memberships = Memberships(channel: channel)
        datagrams = stream
        localPort = UInt16(channel.localAddress?.port ?? Int(port))
    }

    public nonisolated(nonsending) func send(_ datagram: Datagram) async throws {
        let address = try SocketAddress(datagram.address, mapped: isIPv6)
        let envelope = AddressedEnvelope(
            remoteAddress: address, data: channel.allocator.buffer(bytes: datagram.bytes))
        guard address.isMulticast, let options = channel as? any SocketOptionProvider else {
            return try await channel.writeAndFlush(envelope).get()
        }
        // To every network: nothing tells which ones have members. Each is chosen and written to in one turn of the event
        // loop, so that no other datagram slips in between.
        let interfaces = try Self.multicastInterfaces()
        let channel = channel
        var failure: any Error = MatterError.notFound
        var isSent = false
        for interface in interfaces {
            do {
                try await channel.eventLoop.flatSubmit {
                    options.setIPv6MulticastIF(CUnsignedInt(interface.interfaceIndex)).flatMap {
                        channel.writeAndFlush(envelope)
                    }
                }.get()
                isSent = true
            } catch {
                failure = error
            }
        }
        if !isSent { throw failure }
    }

    /// Listens on every network. Call it again to reach the networks that came since.
    ///
    /// Messages to groups come to ``matterPort``: a transport on another port does not hear them.
    public nonisolated(nonsending) func listen(to multicastHosts: Set<String>) async throws {
        try await memberships.replace(with: multicastHosts)
    }

    /// One device of each interface that carries a local network over IPv6.
    static func multicastInterfaces() throws -> [NIONetworkDevice] {
        var names: Set<String> = []
        return try System.enumerateDevices().filter { device in
            guard device.multicastSupported, case .v6? = device.address,
                // Tunnels and Apple's peer-to-peer links.
                !["lo", "utun", "awdl", "llw", "anpi", "ap", "gif", "stf"].contains(where: device.name.hasPrefix)
            else { return false }
            return names.insert(device.name).inserted
        }
    }

    /// Closes the socket.
    public nonisolated(nonsending) func close() async {
        // It only fails when the socket is closed already.
        try? await channel.close().get()
    }
}

/// The multicast addresses a socket listens to, on each interface.
private actor Memberships {
    private struct Membership: Hashable {
        var host: String
        var interface: String
    }

    private let channel: any Channel
    private var current: Set<Membership> = []

    init(channel: any Channel) { self.channel = channel }

    /// Throws when a new address can't be listened to on any interface.
    func replace(with hosts: Set<String>) async throws {
        guard let multicast = channel as? any MulticastChannel else { throw MatterError.notFound }
        let interfaces = try UDPTransport.multicastInterfaces()
        for membership in current where !hosts.contains(membership.host) {
            current.remove(membership)
            guard let interface = interfaces.first(where: { $0.name == membership.interface }) else { continue }
            try? await multicast.leaveGroup(
                SocketAddress(ipAddress: membership.host, port: 0), device: interface
            ).get()
        }
        var failure: (any Error)?
        for host in hosts {
            let address = try SocketAddress(ipAddress: host, port: 0)
            for interface in interfaces {
                let membership = Membership(host: host, interface: interface.name)
                guard !current.contains(membership) else { continue }
                do {
                    try await multicast.joinGroup(address, device: interface).get()
                    current.insert(membership)
                } catch {
                    failure = error
                }
            }
            if !current.contains(where: { $0.host == host }) { throw failure ?? MatterError.notFound }
        }
    }
}

private final class DatagramHandler: ChannelInboundHandler {
    typealias InboundIn = AddressedEnvelope<ByteBuffer>

    private let continuation: AsyncStream<Datagram>.Continuation

    init(continuation: AsyncStream<Datagram>.Continuation) { self.continuation = continuation }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let envelope = unwrapInboundIn(data)
        guard let address = PeerAddress(envelope.remoteAddress) else { return }
        continuation.yield(Datagram(bytes: Array(envelope.data.readableBytesView), address: address))
    }

    func channelInactive(context: ChannelHandlerContext) { continuation.finish() }

    /// An ICMP error concerns one datagram: the socket stays open.
    func errorCaught(context: ChannelHandlerContext, error: any Error) {}
}

extension SocketAddress {
    /// - Parameter mapped: the socket is an IPv6 one, which reaches IPv4 addresses as `::ffff:a.b.c.d`.
    init(_ address: PeerAddress, mapped: Bool) throws {
        let parts = address.host.split(separator: "%", maxSplits: 1)
        guard let host = parts.first.map(String.init) else { throw MatterError.notFound }
        let isIPv4 = !host.contains(":")
        self = try SocketAddress(ipAddress: isIPv4 && mapped ? "::ffff:" + host : host, port: Int(address.port))
        if parts.count == 2, case .v6(let ipv6) = self {
            let index = unsafe if_nametoindex(String(parts[1]))
            guard index != 0 else { throw MatterError.notFound }
            var raw = ipv6.address
            raw.sin6_scope_id = index
            self = SocketAddress(raw)
        }
    }
}

extension PeerAddress {
    init?(_ address: SocketAddress) {
        guard var host = address.ipAddress, let port = address.port else { return nil }
        if host.hasPrefix("::ffff:"), host.contains(".") { host.removeFirst("::ffff:".count) }
        if case .v6(let ipv6) = address, ipv6.address.sin6_scope_id != 0 {
            // Without the interface, a link-local address could not be answered.
            var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            guard unsafe if_indextoname(ipv6.address.sin6_scope_id, &name) != nil else { return nil }
            host += "%" + String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        }
        self.init(host: host, port: UInt16(port))
    }
}
