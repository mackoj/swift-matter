import MatterTesting
import Testing

@testable import Matter

/// Mistakes in the description of a device: each is an error for its developer, and never a crash for its owner.
///
/// An attribute, a command or an event of another cluster doesn't compile.
@Suite(.timeLimit(.minutes(1))) struct DescriptionTests {
    @Test(
        arguments: [
            ([.onOffLight(id: 1), .plug(id: 1)], .endpointUsedTwice(1)),
            ([.onOffLight(id: 0)], .endpointUsedTwice(0)),
            (
                [DeviceEndpoint(id: 1, deviceTypes: [], clusters: [.groups(), .onOff(isOn: true), .groups()])],
                .clusterUsedTwice(Groups.id, endpoint: 1)
            ),
            (
                [
                    DeviceEndpoint(
                        id: 1, deviceTypes: [], clusters: [ClusterServer(Descriptor.self, revision: 1) { _ in }])
                ],
                .clusterUsedTwice(Descriptor.id, endpoint: 1)
            ),
            ([.colorTemperatureLight(id: 1, range: 0...500)], .invalidWhites(0...500)),
            ([.colorLight(id: 1, range: 153...65_535)], .invalidWhites(153...65_535)),
        ] as [([DeviceEndpoint], DeviceDescriptionError)])
    func aMistakeIsAnError(endpoints: [DeviceEndpoint], error: DeviceDescriptionError) async throws {
        await #expect(throws: error) { try await Home().device(endpoints: endpoints) }
    }

    @Test func aControllerReadsFeaturesByName() async throws {
        // Given
        let home = Home()
        _ = try await home.device(endpoints: [.dimmableLight(id: 1), .occupancySensor(id: 2)])
        let light = try await home.controller().commission(code: try code(), attestation: policy)

        // Then
        #expect(try await light.read(LevelControl.featureMap, endpoint: 1) == [.onOff, .lighting])
        #expect(try await light.read(OccupancySensing.featureMap, endpoint: 2).contains(.passiveInfrared))
        #expect(try await light.read(LevelControl.clusterRevision, endpoint: 1) == 6)
    }
}
