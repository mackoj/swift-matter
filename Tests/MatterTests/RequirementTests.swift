import Matter
import MatterClusters
import MatterTesting
import Testing

/// What a description lacks. The SDK's own conformance tests run on the same endpoints: see `Interop/certification.sh`.
@Suite("Requirements")
struct RequirementTests {
    @Test(arguments: [
        DeviceEndpoint.onOffLight(id: 1), .dimmableLight(id: 1), .colorTemperatureLight(id: 1), .colorLight(id: 1),
        .plug(id: 1), .temperatureSensor(id: 1), .humiditySensor(id: 1), .contactSensor(id: 1, isClosed: true),
        .occupancySensor(id: 1),
    ])
    func whatTheLibraryOffersIsWhole(endpoint: DeviceEndpoint) {
        #expect(endpoint.missingRequirements.map(\.description) == [])
    }

    @Test func whatIsMissingIsNamed() {
        // Given: a fan that says nothing of its speed, and a light without a brightness
        let fan = ClusterServer(FanControl.self, revision: 4) { $0.add(FanControl.fanMode, .off) }
        let endpoint = DeviceEndpoint(
            id: 1, deviceTypes: [.init(id: 0x002b, revision: 3)], clusters: [.identify(type: 0), fan])

        // When
        let missing = endpoint.missingRequirements

        // Then
        #expect(
            missing.map(\.description) == [
                "Fan requires the cluster Groups (0x4)",
                "Fan Control requires the attribute Fan Mode Sequence (0x1)",
                "Fan Control requires the attribute Percent Setting (0x2)",
                "Fan Control requires the attribute Percent Current (0x3)",
            ])
        #expect(missing.first?.deviceType == 0x002b && missing.first?.cluster == Groups.id)
        #expect(missing.last?.deviceType == nil && missing.last?.attribute == FanControl.percentCurrent.id)
    }

    @Test func aCommandCanBeMissing() {
        let groups = ClusterServer(Groups.self, revision: 4) { $0.add(Groups.nameSupport, 0) }
        let plug = DeviceEndpoint(
            id: 1, deviceTypes: [.init(id: 0x010a, revision: 3)],
            clusters: [.identify(type: 0), groups, .scenes(), .onOff(isOn: false)])
        #expect(plug.missingRequirements.map(\.command).contains(Groups.AddGroup.id))
        #expect(
            plug.missingRequirements.first?.description
                == "On/Off Plug-in Unit requires the command Add Group (0x0) of Groups")
    }

    @Test func aDeviceOfYoursIsNotJudged() {
        let endpoint = DeviceEndpoint(id: 1, deviceTypes: [.init(id: 0xfff1_0001, revision: 1)], clusters: [])
        #expect(endpoint.missingRequirements.isEmpty)
    }
}
