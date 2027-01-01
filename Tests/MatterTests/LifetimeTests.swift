import MatterTestCredentials
import MatterTesting
import Testing

@testable import Matter

/// A controller or a device works from its creation to the end, and gives back the network then.
@Suite(.timeLimit(.minutes(1))) struct LifetimeTests {
    /// A network without anyone, which says when it is closed.
    private actor Network: MatterDiscovery, MatterTransport {
        nonisolated let localPort: UInt16 = 5540
        nonisolated let datagrams = AsyncStream<Datagram> { _ in }
        private(set) var closings = 0
        func send(_ datagram: Datagram) {}
        func listen(to multicastHosts: Set<String>) {}
        func advertise(_ advertisements: [MatterAdvertisement], port: UInt16) {}
        func commissionableNodes() -> AsyncStream<CommissionableNode> { AsyncStream { _ in } }
        func addresses(of node: NodeID, compressedFabricID: UInt64) -> AsyncStream<[PeerAddress]> {
            AsyncStream { _ in }
        }
        func close() { closings += 1 }
    }

    private func controller(_ network: Network) async throws -> MatterController {
        await MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: network, discovery: network)
    }

    private func device(
        _ network: Network, endpoints: [DeviceEndpoint] = [.plug(id: 1)]
    ) async throws -> MatterDevice {
        try await MatterDevice(
            configuration: Home.configuration(), endpoints: endpoints,
            attestation: MatterTestCredentials.deviceAttestation(), transport: network, discovery: network,
            storage: InMemoryStorage())
    }

    @Test func stoppingAControllerLetsGoOfTheNetwork() async throws {
        // Given
        let network = Network()
        let controller = try await controller(network)

        // When
        await controller.stop()

        // Then
        #expect(await network.closings == 2)
        await #expect(throws: NodeError.notRunning) { _ = try await controller.commissionableNodes() }
    }

    @Test func aForgottenControllerLetsGoOfTheNetwork() async throws {
        // Given
        let network = Network()
        var controller: MatterController? = try await controller(network)
        var nodes: AsyncStream? = try await controller?.commissionableNodes()
        controller = nil
        try await Task.sleep(for: .milliseconds(50))
        #expect(await network.closings == 0, "a stream holds its controller")

        // When
        _ = nodes
        nodes = nil

        // Then
        #expect(try await eventually { await network.closings == 2 })
    }

    @Test func aStoppedDeviceSaysSo() async throws {
        // Given
        let network = Network()
        let device = try await device(network)

        // When
        await device.stop()

        // Then
        #expect(await network.closings == 2)
        await #expect(throws: MatterError.notRunning) { try await device.set(OnOff.onOff, to: true, endpoint: 1) }
        await #expect(throws: MatterError.notRunning) { try await device.openCommissioningWindow() }
        await #expect(throws: MatterError.notRunning) { try await device.factoryReset() }
    }

    @Test func aForgottenDeviceLetsGoOfTheNetwork() async throws {
        // Given
        let network = Network()
        var device: MatterDevice? = try await device(network)
        var values = await device?.values(of: OnOff.onOff, endpoint: 1)
        device = nil
        try await Task.sleep(for: .milliseconds(50))
        #expect(await network.closings == 0, "a stream holds its device")

        // When
        _ = values
        values = nil

        // Then
        #expect(try await eventually { await network.closings == 2 })
    }

    @Test func aDeviceThatCannotStartLetsGoOfTheNetwork() async throws {
        let network = Network()
        await #expect(throws: DeviceDescriptionError.endpointUsedTwice(1)) {
            try await device(network, endpoints: [.plug(id: 1), .plug(id: 1)])
        }
        #expect(await network.closings == 2)
    }

    @Test func aSubscriptionEndsWithTheController() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let controller = try await home.controller()
        let light = try await controller.commission(code: try code(), attestation: policy)
        var values = light.values(of: OnOff.onOff, endpoint: 1).makeAsyncIterator()
        #expect(try await values.next() == false)

        // When
        await controller.stop()

        // Then
        #expect(try await values.next() == nil)
    }
}
