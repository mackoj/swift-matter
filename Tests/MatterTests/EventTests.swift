import MatterTesting
import Testing

@testable import Matter

extension MatterController {
    func setReportMargin(_ margin: Duration) { reportMargin = margin }
}

extension MatterDevice {
    fileprivate func setReporting(_ isReporting: Bool) {
        for id in subscriptions.keys {
            subscriptions[id]?.state = isReporting ? .reporting : .waiting(since: .now, due: nil)
            subscriptions[id]?.nextEvent = eventLog.nextNumber
        }
    }
}

private enum Button: Cluster {
    static let id: ClusterID = 0xfff1_fc01

    struct Pressed: ClusterEvent {
        typealias Cluster = Button
        static let id: EventID = 0x00
        static let priority = EventPriority.info
        var count: UInt32
        var note = ""

        init(count: UInt32, note: String = "") {
            self.count = count
            self.note = note
        }
        var tlv: TLVValue { .fields([0: count.tlv, 1: note.tlv]) }
        init(tlv: TLVValue) throws(TLVError) {
            count = try tlv.field(0).unsigned()
            note = try tlv.field(1).text()
        }
    }

    static var endpoint: DeviceEndpoint {
        DeviceEndpoint(
            id: 1, deviceTypes: [.init(id: 0x000f, revision: 3)],
            clusters: [ClusterServer(Button.self, revision: 1) { $0.add(Pressed.self) }])
    }
}

private let accessChanges = EventPath(endpoint: 0, cluster: 0x001f, event: 0x0000)
private let accessControlList = AccessControl.Attribute<[TLVValue]>(AccessControl.acl.id)

private func records(_ reports: [EventReport]) throws -> [EventRecord] { try reports.map { try $0.result.get() } }

@Suite(.serialized, .timeLimit(.minutes(1))) struct EventTests {
    @Test func theLogForgetsTheLeastImportantFirst() {
        // Given
        var log = EventLog()
        let path = EventPath(endpoint: 0, cluster: 1, event: 2)
        log.append(path, .null, priority: .critical, uptime: .milliseconds(0), fabric: nil)
        for _ in 1..<EventLog.capacity {
            log.append(path, .null, priority: .info, uptime: .milliseconds(0), fabric: nil)
        }

        // When
        log.append(path, .null, priority: .info, uptime: .milliseconds(0), fabric: nil)

        // Then
        #expect(log.entries.count == EventLog.capacity)
        #expect(log.entries.map(\.record.number) == [0] + Array(2...UInt64(EventLog.capacity)))
    }

    @Test func aControllerReadsEvents() async throws {
        // Given
        let home = Home()
        let device = try await home.device(endpoints: [Button.endpoint])
        let node = try await home.controller().commission(code: try code(), attestation: policy)

        // When
        // Together they are longer than a message.
        let note = String(repeating: "x", count: 500)
        for count in 1...5 as ClosedRange<UInt32> {
            try await device.send(Button.Pressed(count: count, note: note), endpoint: 1)
        }

        // Then
        let all = try records(try await node.readEvents([EventPath(endpoint: 1)]))
        #expect(try all.map { try $0.value(as: Button.Pressed.self).count } == [1, 2, 3, 4, 5])
        #expect(all.map(\.priority) == Array(repeating: .info, count: 5))
        let last = try records(try await node.readEvents([EventPath(Button.Pressed.self)], from: all[3].number))
        #expect(last == Array(all[3...]))
    }

    @Test(
        arguments: [
            (EventPath(endpoint: 9, cluster: 0x0028, event: 0), .unsupportedEndpoint),
            (EventPath(endpoint: 1, cluster: 0x0028, event: 0), .unsupportedCluster),
            (EventPath(endpoint: 0, cluster: 0x0028, event: 9), .unsupportedEvent),
        ] as [(EventPath, InteractionStatus)])
    func aPathThatLeadsNowhereIsRefused(_ path: EventPath, _ expected: InteractionStatus) async throws {
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        let reports = try await node.readEvents([path])
        #expect(reports.map(\.result) == [.failure(expected)])
    }

    @Test func anEventMustBeDeclaredAndShort() async throws {
        let home = Home()
        let device = try await home.device(endpoints: [Button.endpoint])
        await #expect(throws: InteractionStatus.unsupportedEvent) {
            try await device.send(Button.Pressed(count: 1), endpoint: 0)
        }
        await #expect(throws: InteractionStatus.resourceExhausted) {
            try await device.send(Button.Pressed(count: 1, note: String(repeating: "x", count: 900)), endpoint: 1)
        }
    }

    @Test func aSubscriberHearsOfEventsAtOnce() async throws {
        // Given
        let home = Home()
        let device = try await home.device(endpoints: [Button.endpoint])
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        try await device.send(Button.Pressed(count: 1), endpoint: 1)

        // When
        var events = node.events(of: Button.Pressed.self, endpoint: 1).makeAsyncIterator()

        // Then
        #expect(try await events.next()?.count == 1)
        try await device.send(Button.Pressed(count: 2), endpoint: 1)
        #expect(try await events.next()?.count == 2)
    }

    @Test func aFollowedEventComesOnceThroughARestart() async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let device = try await home.device(endpoints: [Button.endpoint], storage: storage, savesEventLog: true)
        let controller = try await home.controller()
        await controller.setReportMargin(.milliseconds(100))
        let node = try await controller.commission(code: try code(), attestation: policy)
        try await device.send(Button.Pressed(count: 1), endpoint: 1)
        var events = node.updates(of: [], events: [EventPath(Button.Pressed.self)], maxInterval: .seconds(1))
            .makeAsyncIterator()
        guard case .events(let first)? = await events.next() else { throw MatterError.notFound }
        #expect(try records(first).map { try $0.value(as: Button.Pressed.self).count } == [1])

        // When
        await device.stop()
        let restarted = try await home.device(
            endpoints: [Button.endpoint], storage: storage, savesEventLog: true)
        try await restarted.send(Button.Pressed(count: 2), endpoint: 1)

        // Then
        guard case .unreachable? = await events.next() else { throw MatterError.notFound }
        var next = await events.next()
        while case .unreachable = next { next = await events.next() }
        guard case .events(let second)? = next else { throw MatterError.notFound }
        #expect(try records(second).map { try $0.value(as: Button.Pressed.self).count } == [2])
    }

    @Test(arguments: [false, true]) func theLogIsSavedWhenAsked(_ savesEventLog: Bool) async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let device = try await home.device(
            endpoints: [Button.endpoint], storage: storage, savesEventLog: savesEventLog)
        try await device.send(Button.Pressed(count: 1), endpoint: 1)
        let old = await device.eventLog.entries
        await device.stop()

        // When
        let restarted = try await home.device(
            port: 5541, endpoints: [Button.endpoint], storage: storage, savesEventLog: savesEventLog)

        // Then
        let new = await restarted.eventLog.entries
        // The last of the saved ones says that the device stopped.
        #expect(Array(new.dropLast(2).dropLast(savesEventLog ? 1 : 0)) == (savesEventLog ? old : []))
        #expect(new.map(\.record.path.event).suffix(2) == [BasicInformation.StartUp.id, 0x0003])
        let firstNew = try #require(new.suffix(2).first?.record.number)
        #expect(try firstNew > #require(old.last?.record.number))
    }

    @Test func theNumbersGrowWithoutASaveForEach() async throws {
        // Given
        let home = Home()
        let storage = InMemoryStorage()
        let device = try await home.device(endpoints: [Button.endpoint], storage: storage)
        let saved = await storage.bytes

        // When
        for count in 0..<100 as Range<UInt32> { try await device.send(Button.Pressed(count: count), endpoint: 1) }

        // Then
        #expect(await storage.bytes == saved)
    }

    @Test func accessChangesAreToldToTheirFabricOnly() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let node = try await home.controller(port: 1).commission(code: try code(), attestation: policy)
        let other = try await home.controller(port: 2).commission(
            try await node.openCommissioningWindow(), attestation: policy)
        let list = try await node.read(accessControlList, endpoint: 0)
        let viewer = AccessControlEntry(
            fabric: 1, privilege: .view, mode: AccessControlEntry.certificateMode, subjects: [5], targets: [])

        // When
        try await node.write(accessControlList, list + [viewer.tlv], endpoint: 0)

        // Then
        func changes(_ node: MatterNode) async throws -> [(kind: UInt8, fabric: UInt8)] {
            try records(try await node.readEvents([accessChanges])).map {
                (try $0.fields.field(3).unsigned(), try $0.fields.field(0xfe).unsigned())
            }
        }
        // Commissioning adds an entry. The write clears the list, then adds both.
        let mine = try await changes(node)
        #expect(mine.map(\.kind) == [1, 2, 1, 1])
        #expect(mine.map(\.fabric) == [1, 1, 1, 1])
        let others = try await changes(other)
        #expect(others.map(\.kind) == [1])
        #expect(others.map(\.fabric) == [2])
    }

    /// Section 9.10.9.1, in the SDK's order.
    @Test func aListWrittenWholeIsComparedEntryByEntry() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        func entry(_ subject: NodeID) -> TLVValue {
            AccessControlEntry(
                fabric: 1, privilege: .view, mode: AccessControlEntry.certificateMode, subjects: [subject], targets: []
            ).tlv
        }
        let peer = SessionPeer.node(7, fabric: 1, authenticatedTags: [])

        // When
        await device.recordAccessChange(from: [entry(1)], to: [entry(1), entry(2)], by: peer)
        await device.recordAccessChange(from: [entry(1), entry(2), entry(3)], to: [entry(4)], by: peer)

        // Then
        let entries = await device.eventLog.entries.suffix(5)
        #expect(entries.map { $0.record.fields[3] } == [0, 1, 0, 2, 2].map(TLVValue.uint))
        #expect(
            entries.map { $0.record.fields[4] } == [entry(1), entry(2), entry(4), entry(3), entry(2)])
        #expect(entries.allSatisfy { $0.record.fields[1] == .uint(7) && $0.record.fields[2] == .null })
    }

    @Test func aDeviceSaysThatItStopsAndLeaves() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let controller = try await home.controller(port: 1)
        let node = try await controller.commission(code: try code(), attestation: policy)
        let other = try await home.controller(port: 2).commission(
            try await node.openCommissioningWindow(), attestation: policy)
        var leaves = node.events(of: BasicInformation.Leave.self, endpoint: 0).makeAsyncIterator()
        // The subscription has started once this one's first report, which comes after, is there.
        var stops = other.updates(of: [], events: [EventPath(cluster: BasicInformation.id)]).makeAsyncIterator()
        _ = await stops.next()
        while await device.subscriptions.values.filter({ $0.state != .starting }).count < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }

        // When
        try await node.remove()

        // Then
        #expect(try await leaves.next()?.fabric == 1)
        guard case .events(let left)? = await stops.next() else { throw MatterError.notFound }
        #expect(left.map(\.path.event) == [BasicInformation.Leave.id])
        await device.stop()
        guard case .events(let stopped)? = await stops.next() else { throw MatterError.notFound }
        #expect(stopped.map(\.path.event) == [BasicInformation.ShutDown.id])
    }

    @Test func theLastReportWaitsForTheOneUnderWay() async throws {
        // Given
        let home = Home()
        let device = try await home.device()
        let node = try await home.controller().commission(code: try code(), attestation: policy)
        var updates = node.updates(of: [], events: [EventPath(cluster: BasicInformation.id)]).makeAsyncIterator()
        _ = await updates.next()
        while await !device.subscriptions.values.contains(where: { $0.state != .starting }) {
            try await Task.sleep(for: .milliseconds(10))
        }

        // When
        await device.setReporting(true)
        let end = Task {
            await device.reportLast(BasicInformation.ShutDown.self) { _ in true }
            return ContinuousClock.now
        }
        try await Task.sleep(for: .milliseconds(100))
        let endOfTheOther = ContinuousClock.now
        await device.setReporting(false)

        // Then
        #expect(await end.value >= endOfTheOther)
    }

    @Test func aTimeCanBeRelativeToTheOneBefore() throws {
        // Given
        func event(_ tag: UInt8, _ time: UInt64) -> TLVValue {
            .fields([
                1: .fields([
                    0: EventPath(endpoint: 0, cluster: 1, event: 2).tlv, 1: .uint(1), 2: .uint(1),
                    3: tag == 3 ? .uint(time) : nil, 4: tag == 4 ? .uint(time) : nil, 5: tag == 5 ? .uint(time) : nil,
                    6: tag == 6 ? .uint(time) : nil,
                ])
            ])
        }
        func times(_ events: TLVValue...) throws -> [EventTime] {
            try records(ReportData(TLVValue.fields([2: .array(events)]).encoded()).events).map(\.time)
        }

        // Then
        #expect(
            try times(event(4, 10), event(6, 5), event(3, 100), event(5, 1))
                == [
                    .sinceStart(.milliseconds(10)), .sinceStart(.milliseconds(15)),
                    .date(MatterDate(since1970: .milliseconds(100))),
                    .date(MatterDate(since1970: .milliseconds(101))),
                ])
        #expect(throws: TLVError.self) { try times(event(6, 5)) }
        #expect(throws: TLVError.self) { try times(event(4, .max), event(6, 1)) }
    }
}
