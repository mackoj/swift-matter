import MatterTesting
import Testing

@testable import Matter

/// Each thing that goes wrong has its own error, which an app can turn into advice.
@Suite(.timeLimit(.minutes(1))) struct ErrorTests {
    private func answer(_ body: () async throws(CommissioningError) -> Void) async -> CommissioningError? {
        do { try await body() } catch { return error }
        return nil
    }

    @Test func aBadCodeIsNotLookedFor() async throws {
        let controller = try await Home().controller()
        await #expect(throws: CommissioningError.invalidCode(.wrongDigit)) {
            try await controller.commission(code: "34970112333", attestation: policy)
        }
    }

    /// The digits say which devices to try, and the device says that the passcode is another one.
    @Test func aWrongPasscodeIsTold() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let code = SetupPayload(passcode: try Passcode(20_202_022), discriminator: try Discriminator(3840)).manualCode

        // When
        let controller = try await home.controller()
        let error = await answer { () async throws(CommissioningError) in
            _ = try await controller.commission(code: code, attestation: policy)
        }

        // Then
        #expect(error == .wrongPasscode)
    }

    @Test func aDeviceAddedTwiceSaysSo() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()
        _ = try await controller.commission(code: try code(), attestation: policy)
        try await device.openCommissioningWindow()

        // Then
        await #expect(throws: CommissioningError.alreadyAdded) {
            try await controller.commission(code: try code(), attestation: policy)
        }
    }

    @Test func aDeviceTakesSoManyFabrics() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        for port in 1...5 as ClosedRange<UInt16> {
            _ = try await home.controller(port: port).commission(code: try code(), attestation: policy)
            try await device.openCommissioningWindow()
        }

        // Then
        let controller = try await home.controller(port: 6)
        await #expect(throws: CommissioningError.tooManyFabrics) {
            try await controller.commission(code: try code(), attestation: policy)
        }
    }

    @Test func aResetDeviceDoesNotKnowItsController() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller()
        let light = try await controller.commission(code: try code(), attestation: policy)

        // When
        try await device.factoryReset()

        // Then
        await #expect(throws: NodeError.notInFabric) { try await light.read(OnOff.onOff, endpoint: 1) }
    }

    /// A command that got no answer may have been carried out, and a question can be asked again.
    @Test func silenceAfterACommandIsNotLikeAnAbsence() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        _ = try await light.read(OnOff.onOff, endpoint: 1)

        // When
        await home.network.setDelivery { _ in .lost }

        // Then
        await #expect(throws: NodeError.noAnswer) { try await light.invoke(OnOff.On(), endpoint: 1) }
    }

    @Test func cancellingEndsTheWaitAtOnce() async throws {
        // Given
        let controller = try await Home().controller()
        let start = ContinuousClock.now

        // When
        let reading = Task { try await controller.node(42).read(OnOff.onOff, endpoint: 1) }
        let adding = Task { try await controller.commission(code: try code(), attestation: policy) }
        try await Task.sleep(for: .milliseconds(50))
        reading.cancel()
        adding.cancel()

        // Then
        await #expect(throws: NodeError.cancelled) { try await reading.value }
        await #expect(throws: CommissioningError.cancelled) { try await adding.value }
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test func aStoppedControllerSaysSo() async throws {
        // Given
        let controller = try await Home().controller()
        let reading = Task { try await controller.node(42).read(OnOff.onOff, endpoint: 1) }
        try await Task.sleep(for: .milliseconds(50))

        // When
        await controller.stop()

        // Then
        await #expect(throws: NodeError.notRunning) { try await reading.value }
        await #expect(throws: NodeError.notRunning) { try await controller.node(42).read(OnOff.onOff, endpoint: 1) }
        await #expect(throws: CommissioningError.notRunning) {
            try await controller.commission(code: try code(), attestation: policy)
        }
    }
}
