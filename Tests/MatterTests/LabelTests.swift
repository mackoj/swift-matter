import Matter
import MatterClusters
import MatterTesting
import Testing

/// A cluster of `MatterClusters`, on a device and through a controller.
@Suite("Labels")
struct LabelTests {
    @Test func aControllerReadsAndWritesTheLabelsOfADevice() async throws {
        // Given
        let kitchen = UserLabel.Label(label: "room", value: "kitchen")
        let server = ClusterServer(UserLabel.self, revision: 1) { cluster in
            cluster.add(UserLabel.labelList, [], write: .manage, isPersistent: true)
        }
        let home = Home()
        let device = try await home.device(
            endpoints: [.init(id: 1, deviceTypes: [.init(id: 0x0100, revision: 3)], clusters: [server])])
        let node = try await home.controller().commission(code: code(), attestation: policy)

        // When
        try await node.write(UserLabel.labelList, [kitchen], endpoint: 1)

        // Then
        #expect(try await node.read(UserLabel.labelList, endpoint: 1) == [kitchen])
        #expect(await device.value(of: UserLabel.labelList, endpoint: 1) == [kitchen])
    }
}
