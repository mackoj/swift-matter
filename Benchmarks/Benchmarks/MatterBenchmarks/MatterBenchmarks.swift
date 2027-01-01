import Benchmark
import Matter
import MatterTestCredentials
import MatterTesting

/// A light and its controller, on a network in memory: the time is that of the library alone.
private struct Home {
    let device: MatterDevice
    let controller: MatterController
    let light: MatterNode

    init() async throws {
        let network = InMemoryNetwork()
        let configuration = try DeviceConfiguration(
            vendorID: .test, productID: 0x8000, vendorName: "Example", productName: "Lamp", serialNumber: "0001",
            uniqueID: "5b1f0c", passcode: Passcode(20_202_021), discriminator: Discriminator(3840))
        device = try await MatterDevice(
            configuration: configuration, endpoints: [.dimmableLight(id: 1)],
            attestation: MatterTestCredentials.deviceAttestation(), transport: network.transport(),
            discovery: network.discovery, storage: InMemoryStorage())
        try await device.start()
        controller = MatterController(
            authority: try FabricAuthority(vendorID: .test), transport: await network.transport(),
            discovery: network.discovery)
        await controller.start()
        light = try await controller.commission(
            configuration.setupPayload, attestation: MatterTestCredentials.attestationPolicy)
    }

    func stop() async {
        await controller.stop()
        await device.stop()
    }
}

let benchmarks: @Sendable () -> Void = {
    Benchmark.defaultConfiguration = .init(
        metrics: [.wallClock, .mallocCountTotal], warmupIterations: 3, maxDuration: .seconds(5), maxIterations: 1000)

    // Both handshakes, with the setup code then with certificates, and everything in between.
    Benchmark("Commission", configuration: .init(maxIterations: 50)) { benchmark in
        let home = try await Home()
        benchmark.stopMeasurement()
        await home.stop()
    }

    Benchmark("Read an attribute", configuration: .init(scalingFactor: .kilo, maxIterations: 20)) { benchmark in
        let home = try await Home()
        benchmark.startMeasurement()
        for _ in benchmark.scaledIterations { blackHole(try await home.light.read(OnOff.onOff, endpoint: 1)) }
        benchmark.stopMeasurement()
        await home.stop()
    }

    Benchmark("Read everything", configuration: .init(maxIterations: 50)) { benchmark in
        let home = try await Home()
        benchmark.startMeasurement()
        blackHole(try await home.light.read([AttributePath()]))
        benchmark.stopMeasurement()
        await home.stop()
    }
}
