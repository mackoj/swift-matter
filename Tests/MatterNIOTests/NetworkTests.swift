import MDNS
import Matter
import MatterTestCredentials
import NIOCore
import MatterTesting
import Testing

@testable import MatterNIO

/// `::1` only where the host has IPv6, which containers often lack.
private let loopbacks: [String] = {
    let hasIPv6 = (try? System.enumerateDevices().contains { $0.address?.ipAddress == "::1" }) ?? false
    return ["127.0.0.1"] + (hasIPv6 ? ["::1"] : [])
}()

@Suite(.timeLimit(.minutes(1))) struct NetworkTests {
    @Test(arguments: loopbacks) func datagramsGoBothWays(host: String) async throws {
        // Given
        let server = try await UDPTransport()
        let client = try await UDPTransport()

        // When
        try await client.send(Datagram(bytes: [1, 2], address: PeerAddress(host: host, port: server.localPort)))
        let request = try #require(await server.datagrams.first { _ in true })
        try await server.send(Datagram(bytes: [3], address: request.address))
        let response = try #require(await client.datagrams.first { _ in true })

        // Then
        #expect(request == Datagram(bytes: [1, 2], address: PeerAddress(host: host, port: client.localPort)))
        #expect(response == Datagram(bytes: [3], address: PeerAddress(host: host, port: server.localPort)))
        await client.close()
        await server.close()
    }

    @Test func aMulticastAddressReachesThoseThatListen() async throws {
        // Given
        let group = "ff35:40:fd11:2233:4455:6677:8800:102"
        let server = try await UDPTransport()
        let client = try await UDPTransport()
        var received = server.datagrams.makeAsyncIterator()
        let address = PeerAddress(host: group, port: server.localPort)
        let end = PeerAddress(host: "127.0.0.1", port: server.localPort)
        guard try !UDPTransport.multicastInterfaces().isEmpty else {
            // Without a local network over IPv6, both ends say so.
            await #expect(throws: MatterError.notFound) { try await server.listen(to: [group]) }
            await #expect(throws: (any Error).self) {
                try await client.send(Datagram(bytes: [1], address: address))
            }
            return
        }

        // When
        try await client.send(Datagram(bytes: [1], address: address))
        try await client.send(Datagram(bytes: [2], address: end))

        // Then
        #expect(await received.next()?.bytes == [2])

        // When
        try await server.listen(to: [group])
        try await client.send(Datagram(bytes: [3], address: address))

        // Then
        #expect(await received.next()?.bytes == [3])
        await client.close()
        await server.close()
    }

    @Test func scopedAddressesRoundTrip() throws {
        let loopback = try #require(
            ["lo0", "lo"].first { (try? SocketAddress(.init(host: "fe80::1%\($0)"), mapped: true)) != nil })
        let address = PeerAddress(host: "fe80::1%\(loopback)", port: 5540)
        #expect(PeerAddress(try SocketAddress(address, mapped: true)) == address)
        #expect(throws: MatterError.notFound) {
            try SocketAddress(PeerAddress(host: "fe80::1%nothing9", port: 1), mapped: true)
        }
    }

    @Test func recordsFollowTheSpecification() throws {
        // When
        let waiting = MulticastDiscovery.service(
            .commissionable(
                discriminator: try Discriminator(3840), vendorID: 0xfff1, productID: 0x8000, deviceType: 0x0100,
                name: "Lamp",
                isEnhanced: false), instance: "DD200C20D25AE5F7", host: "B75AFB458ECD", port: 5540)
        let member = MulticastDiscovery.service(
            .operational(compressedFabricID: 0x87e1_b004_e235_a130, nodeID: 0x8fc7_7724_01cd_0696),
            instance: "", host: "B75AFB458ECD", port: 5540)

        // Then
        #expect(waiting.subtypes == ["_L3840", "_S15", "_V65521", "_CM", "_T256"])
        let txt = Dictionary(uniqueKeysWithValues: waiting.txt.map { ($0.key, $0.value) })
        #expect(txt == ["D": "3840", "VP": "65521+32768", "CM": "1", "DT": "256", "DN": "Lamp"])
        #expect(
            MulticastDiscovery.node(txt, addresses: [PeerAddress(host: "::1")])
                == CommissionableNode(
                    discriminator: try Discriminator(3840), vendorID: 0xfff1, productID: 0x8000, name: "Lamp",
                    addresses: [PeerAddress(host: "::1")]))
        // The example of section 4.3.2.
        #expect(member.instance == "87E1B004E235A130-8FC7772401CD0696")
        #expect(member.subtypes == ["_I87E1B004E235A130"])
    }

    @Test func aClosedTransportGivesItsPortBack() async throws {
        // Given
        let transport = try await UDPTransport()
        await #expect(throws: (any Error).self) { try await UDPTransport(port: transport.localPort) }

        // When
        await transport.close()

        // Then
        for await _ in transport.datagrams {}
        await (try await UDPTransport(port: transport.localPort)).close()
    }

    /// Over the sockets of the host's loopback, with a known address.
    @Test func aDeviceIsCommissionedOverUDP() async throws {
        // Given
        let configuration = try DeviceConfiguration(
            vendorID: 0xfff1, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "1",
            uniqueID: "1", passcode: Passcode(20_202_021), discriminator: Discriminator(100))
        let socket = try await UDPTransport()
        let device = try await MatterDevice(
            configuration: configuration, endpoints: [.onOffLight(id: 1)],
            attestation: MatterTestCredentials.deviceAttestation(), transport: socket, discovery: NoDiscovery(),
            storage: InMemoryStorage())
        let controller = await MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: try await UDPTransport(),
            discovery: NoDiscovery())

        // When
        let light = try await controller.commission(
            configuration.setupPayload, at: PeerAddress(host: "127.0.0.1", port: socket.localPort),
            attestation: MatterTestCredentials.attestationPolicy)
        try await light.invoke(OnOff.On(), endpoint: 1)

        // Then
        #expect(await device.value(of: OnOff.onOff, endpoint: 1) == true)
        await controller.stop()
        await device.stop()
    }
}

private struct NoDiscovery: MatterDiscovery {
    func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) {}
    func commissionableNodes() -> AsyncStream<CommissionableNode> { AsyncStream { $0.finish() } }
    func addresses(of node: NodeID, compressedFabricID: UInt64) -> AsyncStream<[PeerAddress]> {
        AsyncStream { $0.finish() }
    }
    func close() {}
}
