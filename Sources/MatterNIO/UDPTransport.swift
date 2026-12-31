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
        self.channel = channel
        self.isIPv6 = isIPv6
        datagrams = stream
        localPort = UInt16(channel.localAddress?.port ?? Int(port))
    }

    public func send(_ datagram: Datagram) async throws {
        let address = try SocketAddress(datagram.address, mapped: isIPv6)
        let envelope = AddressedEnvelope(
            remoteAddress: address, data: channel.allocator.buffer(bytes: datagram.bytes))
        try await channel.writeAndFlush(envelope).get()
    }

    /// Closes the socket.
    public func close() async throws { try await channel.close().get() }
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
