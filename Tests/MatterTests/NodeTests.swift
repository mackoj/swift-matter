import MatterTesting
import Testing

@testable import Matter

/// What an app asks a node it knows nothing about, and how it learns that the node is gone.
@Suite(.timeLimit(.minutes(1))) struct NodeTests {
    /// It keeps the device and the controller for the whole test.
    private let home = Home()

    private func light(_ endpoints: [DeviceEndpoint]) async throws -> (device: MatterDevice, node: MatterNode) {
        let device = try await home.device(endpoints: endpoints)
        return (device, try await home.controller().commission(code: try code(), attestation: policy))
    }

    // MARK: Any number of paths

    @Test func thirtyAttributesAreReadNineAtATime() async throws {
        // Given
        let node = try await light((1...30).map { .onOffLight(id: EndpointID(rawValue: $0)) }).node
        let paths = (1...30).map { AttributePath.attribute(OnOff.onOff, endpoint: EndpointID(rawValue: $0)) }

        // When
        let reports = try await node.read(paths)

        // Then
        #expect(reports.map(\.path) == paths)
        #expect(try reports.value(of: OnOff.onOff, endpoint: 30) == false)
        #expect(try reports.value(of: OnOff.onOff, endpoint: 31) == nil)
        #expect(try reports.value(of: OnOff.onTime, endpoint: 1) == nil)
    }

    @Test func aRefusalIsNotAnAbsence() async throws {
        let node = try await light([.onOffLight(id: 1)]).node
        let reports = try await node.read([.attribute(OnOff.onOff, endpoint: 9)])
        #expect(throws: NodeError.refused(.unsupportedEndpoint, clusterCode: nil)) {
            try reports.value(of: OnOff.onOff, endpoint: 9)
        }
    }

    @Test func aLongSubscriptionBringsWhatWasAskedOnly() async throws {
        // Given
        let (device, node) = try await light((1...5).map { .dimmableLight(id: EndpointID(rawValue: $0)) })
        let paths = (1...5).map { AttributePath.attribute(OnOff.onOff, endpoint: EndpointID(rawValue: $0)) }
        let absent = AttributePath.attribute(OnOff.onOff, endpoint: 7)
        var updates = node.updates(of: paths + [absent]).makeAsyncIterator()

        // When
        guard case .reports(let first)? = await updates.next() else { throw MatterError.notFound }
        try await device.set(LevelControl.currentLevel, to: 9, endpoint: 2)
        try await device.set(OnOff.onOff, to: true, endpoint: 5)
        guard case .reports(let second)? = await updates.next() else { throw MatterError.notFound }

        // Then
        #expect(Set(first.map(\.path)) == Set(paths + [absent]))
        #expect(first.first { $0.path == absent }?.result == .failure(.unsupportedAttribute))
        #expect(second.map(\.path) == [paths[4]])
        #expect(await device.subscriptions.count == 1)
        #expect(await device.subscriptions.values.allSatisfy { $0.request.paths.count <= 3 })
    }

    @Test(
        arguments: [
            (3, [.init(endpoint: 1, cluster: 6, attribute: 0), .init(endpoint: 1, cluster: 6, attribute: 1)]),
            (1, [.init(endpoint: 1, cluster: 6)]), (0, [.init()]),
        ] as [(Int, [AttributePath])])
    func pathsGetWiderToBeFewer(limit: Int, expected: [AttributePath]) {
        let paths = (0...1).map { AttributePath(endpoint: 1, cluster: 6, attribute: AttributeID(rawValue: $0)) }
        #expect(Followed(attributes: paths, events: []).paths(atMost: limit).attributes == expected)
    }

    @Test func olderNodesDoNotTellTheirLimits() throws {
        #expect(try PathLimits(tlv: .fields([0: .uint(3), 1: .uint(3)])) == .least)
        #expect(try PathLimits(tlv: .fields([4: .uint(20), 5: .uint(6)])) == PathLimits(read: 20, subscribe: 6))
    }

    // MARK: Endpoints

    @Test func anUnknownDeviceTellsWhatItIs() async throws {
        // Given
        let node = try await light([.dimmableLight(id: 1), .temperatureSensor(id: 2)]).node

        // When
        let endpoints = try await node.readEndpoints()

        // Then
        #expect(endpoints.map(\.id) == [0, 1, 2])
        #expect(endpoints.map(\.parent) == [nil, 0, 0])
        #expect(endpoints[1].deviceTypes.map(\.id) == [0x0101])
        #expect(endpoints[1].features(of: LevelControl.self) == [.onOff, .lighting])
        #expect(endpoints[2].features(of: LevelControl.self) == nil)
        #expect(endpoints[2].clusters.contains(TemperatureMeasurement.id))
    }

    /// An aggregator, endpoint 1, lists all that is behind it, and a chandelier, endpoint 2, its two lamps.
    @Test func aBridgeHasParts() throws {
        // Given
        var values: [AttributePath: TLVValue] = [:]
        let parts: [EndpointID: [EndpointID]] = [0: [1, 2, 3, 4], 1: [2, 3, 4], 2: [3, 4], 3: [], 4: [], 5: []]
        for (id, parts) in parts {
            values[.attribute(Descriptor.parts, endpoint: id)] = parts.tlv
            values[.attribute(Descriptor.serverClusters, endpoint: id)] = [Descriptor.id].tlv
        }
        let tag = Descriptor.Tag(namespace: 8, tag: 1, label: "Right")
        values[.attribute(Descriptor.tags, endpoint: 4)] = [tag].tlv

        // When
        let (endpoints, isWhole) = NodeEndpoint.all(in: values)

        // Then: endpoint 5 has gone
        #expect(endpoints.map(\.id) == [0, 1, 2, 3, 4])
        #expect(endpoints.map(\.parent) == [nil, 0, 1, 2, 2])
        #expect(endpoints[4].tags == [tag])
        #expect(isWhole)
        values[.attribute(Descriptor.serverClusters, endpoint: 3)] = nil
        #expect(!NodeEndpoint.all(in: values).isWhole)
    }

    /// A node keeps few subscriptions: an app that follows everything doesn't need another one for the endpoints.
    @Test func theReportsOfAWholeNodeTellItsEndpoints() async throws {
        // Given
        let node = try await light([.dimmableLight(id: 1), .temperatureSensor(id: 2)]).node
        var updates = node.updates(of: [AttributePath()]).makeAsyncIterator()
        var values: [AttributePath: TLVValue] = [:]

        // When
        guard case .reports(let reports) = await updates.next() else {
            Issue.record("The node told nothing.")
            return
        }
        for report in reports { values[report.path] = try report.result.get() }

        // Then
        #expect(NodeEndpoint.all(reportedIn: values) == (try await node.readEndpoints()))
        #expect(NodeEndpoint.all(reportedIn: [:]).isEmpty)
    }

    @Test func anEndpointThatGoesIsNoticed() async throws {
        // Given
        let (device, node) = try await light([.onOffLight(id: 1), .onOffLight(id: 2)])
        var endpoints = node.endpoints().makeAsyncIterator()
        #expect(try await endpoints.next()?.map(\.id) == [0, 1, 2])

        // When
        await device.setValue([1 as EndpointID].tlv, at: .attribute(Descriptor.parts, endpoint: 0))

        // Then
        #expect(try await endpoints.next()?.map(\.id) == [0, 1])
    }

    // MARK: Presence

    @Test func aLightIsUnpluggedThenPluggedBackIn() async throws {
        // Given
        let node = try await light([.onOffLight(id: 1)]).node
        await node.controller.setReportMargin(.milliseconds(100))
        var presence = node.presence(interval: .seconds(1)).makeAsyncIterator()
        #expect(await presence.next() == .reachable)

        // When
        await home.network.setDelivery { _ in .lost }

        // Then
        guard case .unreachable(let next)? = await presence.next() else { throw MatterError.notFound }
        #expect(next > .now)

        // When
        await home.network.setDelivery { _ in .once }
        await node.reconnect()

        // Then
        var back = await presence.next()
        while case .unreachable = back { back = await presence.next() }
        #expect(back == .reachable)
    }

    @Test func anAttemptCanBeAskedForNow() async throws {
        // Given
        let node = try await light([.onOffLight(id: 1)]).node
        await node.controller.setReportMargin(.milliseconds(100))
        var presence = node.presence(interval: .seconds(1)).makeAsyncIterator()
        _ = await presence.next()
        await home.network.setDelivery { _ in .lost }
        guard case .unreachable(let next)? = await presence.next() else { throw MatterError.notFound }
        await home.network.setDelivery { _ in .once }

        // When
        await node.reconnect()

        // Then
        #expect(await presence.next() == .reachable)
        #expect(.now < next, "before the time that was told")
    }
}
