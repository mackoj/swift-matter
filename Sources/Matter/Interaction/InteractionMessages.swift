enum InteractionOpcode: UInt8 {
    case statusResponse = 0x01
    case readRequest = 0x02
    case subscribeRequest = 0x03
    case subscribeResponse = 0x04
    case reportData = 0x05
    case writeRequest = 0x06
    case writeResponse = 0x07
    case invokeRequest = 0x08
    case invokeResponse = 0x09
    case timedRequest = 0x0a
}

/// The revision every message carries under tag 255 (section 8.1.1).
private let revision = TLVElement(tag: .context(0xff), value: .uint(12))

private func message(_ fields: KeyValuePairs<UInt8, TLVValue?>) -> [UInt8] {
    guard case .structure(let members) = TLVValue.fields(fields) else { return [] }
    return TLVValue.structure(members + [revision]).encoded()
}

/// Names attributes to read or write. A part left out stands for every one.
public struct AttributePath: Hashable, Sendable {
    public var endpoint: EndpointID?
    public var cluster: ClusterID?
    public var attribute: AttributeID?

    public init(endpoint: EndpointID? = nil, cluster: ClusterID? = nil, attribute: AttributeID? = nil) {
        self.endpoint = endpoint
        self.cluster = cluster
        self.attribute = attribute
    }

    init<C: Cluster, Value>(_ attribute: Attribute<C, Value>, endpoint: EndpointID? = nil) {
        self.init(endpoint: endpoint, cluster: attribute.cluster, attribute: attribute.id)
    }

    /// Names an attribute, of every endpoint by default: `.attribute(OnOff.onOff, endpoint: 1)`.
    public static func attribute<C: Cluster, Value>(
        _ attribute: Attribute<C, Value>, endpoint: EndpointID? = nil
    ) -> AttributePath { AttributePath(attribute, endpoint: endpoint) }

    /// - Parameter appends: the data is one item, to add to a list.
    func tlv(appends: Bool = false) -> TLVValue {
        .path([2: endpoint?.tlv, 3: cluster?.tlv, 4: attribute?.tlv, 5: appends ? .null : nil])
    }

    init(tlv: TLVValue) throws(TLVError) {
        guard case .list = tlv else { throw .unexpectedValue }
        if let value = tlv[2] { endpoint = try EndpointID(tlv: value) }
        if let value = tlv[3] { cluster = try ClusterID(tlv: value) }
        if let value = tlv[4] { attribute = try AttributeID(tlv: value) }
    }
}

/// A command of one endpoint.
public struct CommandPath: Hashable, Sendable {
    public var endpoint: EndpointID
    public var cluster: ClusterID
    public var command: CommandID

    public init(endpoint: EndpointID, cluster: ClusterID, command: CommandID) {
        self.endpoint = endpoint
        self.cluster = cluster
        self.command = command
    }

    var tlv: TLVValue { .path([0: endpoint.tlv, 1: cluster.tlv, 2: command.tlv]) }

    /// - Parameter endpoint: stands for the one that a command to a group leaves out.
    init(tlv: TLVValue, endpoint: EndpointID? = nil) throws(TLVError) {
        if let endpoint { self.endpoint = endpoint } else { self.endpoint = try EndpointID(tlv: tlv.field(0)) }
        cluster = try ClusterID(tlv: tlv.field(1))
        command = try CommandID(tlv: tlv.field(2))
    }
}

/// An interaction's status, with the cluster's own code when it has one.
struct StatusCode: Hashable, Sendable {
    var status: InteractionStatus
    var clusterCode: UInt8?

    var tlv: TLVValue { .fields([0: status.rawValue.tlv, 1: clusterCode?.tlv]) }

    init(_ status: InteractionStatus, clusterCode: UInt8? = nil) {
        self.status = status
        self.clusterCode = clusterCode
    }

    init(tlv: TLVValue) throws(TLVError) {
        status = InteractionStatus(rawValue: try tlv.field(0).unsigned())
        clusterCode = try tlv[1]?.unsigned()
    }

    /// The status an error thrown by a handler stands for.
    init(for error: any Error) {
        switch error {
        case MatterError.status(let status, let clusterCode): self.init(status, clusterCode: clusterCode)
        case let status as InteractionStatus: self.init(status)
        case is TLVError: self.init(.invalidDataType)
        default: self.init(.failure)
        }
    }
}

/// One attribute as a node reports it.
public struct AttributeReport: Hashable, Sendable {
    /// Every part is set.
    public var path: AttributePath
    /// Changes whenever the cluster does. `nil` for a failure.
    public var dataVersion: UInt32?
    public var result: Result<TLVValue, InteractionStatus>

    /// The value, or why there is none: ``NodeError/refused(_:clusterCode:)``, or a value of another type.
    public func value<Value: TLVConvertible>(as type: Value.Type = Value.self) throws(NodeError) -> Value {
        switch result {
        case .success(let value): do { return try Value(tlv: value) } catch { throw NodeError(error) }
        case .failure(let status): throw .refused(status, clusterCode: nil)
        }
    }
}

/// A piece of a report as sent: a value, an item of a list too long for one message, or a failure.
struct AttributeReportItem: Hashable, Sendable {
    var path: AttributePath
    var appends = false
    var dataVersion: UInt32 = 0
    var result: Result<TLVValue, StatusCode>

    var tlv: TLVValue {
        switch result {
        case .success(let value):
            .fields([1: .fields([0: dataVersion.tlv, 1: path.tlv(appends: appends), 2: value])])
        case .failure(let status): .fields([0: .fields([0: path.tlv(), 1: status.tlv])])
        }
    }

    init(path: AttributePath, appends: Bool = false, dataVersion: UInt32 = 0, result: Result<TLVValue, StatusCode>) {
        self.path = path
        self.appends = appends
        self.dataVersion = dataVersion
        self.result = result
    }

    init(tlv: TLVValue) throws(TLVError) {
        if let data = tlv[1] {
            let path = try data.field(1)
            self.init(
                path: try AttributePath(tlv: path), appends: path[5] == .null,
                dataVersion: try data[0]?.unsigned() ?? 0, result: .success(try data.field(2)))
        } else {
            let status = try tlv.field(0)
            self.init(
                path: try AttributePath(tlv: status.field(0)), result: .failure(try StatusCode(tlv: status.field(1))))
        }
    }
}

extension StatusCode: Error {}

struct ReadRequest: Hashable, Sendable {
    var paths: [AttributePath]
    var events: [EventPath] = []
    /// Earlier events are left out.
    var firstEvent: UInt64 = 0
    var isFabricFiltered = true
    /// Clusters whose data the reader already has, at these versions.
    var knownVersions: [AttributePath: UInt32] = [:]

    /// Clusters have only the global attributes in common, and no event: no other can be asked of every one
    /// (section 8.2.1.6).
    var isValid: Bool {
        paths.allSatisfy { $0.cluster != nil || $0.attribute.map(ClusterServer.isGlobal) ?? true }
            && events.allSatisfy { $0.cluster != nil || $0.event == nil }
    }

    var encoded: [UInt8] {
        message([
            0: paths.isEmpty ? nil : .array(paths.map { $0.tlv() }), 1: eventsTLV, 2: eventFilterTLV,
            3: .bool(isFabricFiltered),
        ])
    }

    fileprivate var eventsTLV: TLVValue? { events.isEmpty ? nil : .array(events.map(\.tlv)) }
    fileprivate var eventFilterTLV: TLVValue? {
        events.isEmpty || firstEvent == 0 ? nil : .array([.fields([1: firstEvent.tlv])])
    }

    init(
        paths: [AttributePath], events: [EventPath] = [], firstEvent: UInt64 = 0, isFabricFiltered: Bool = true
    ) {
        self.paths = paths
        self.events = events
        self.firstEvent = firstEvent
        self.isFabricFiltered = isFabricFiltered
    }

    /// Reads the fields a read and a subscription share, under their own tags.
    fileprivate init(
        _ tlv: TLVValue, paths pathsTag: UInt8, events eventsTag: UInt8, filters: UInt8, filtered: UInt8,
        versions: UInt8
    ) throws(TLVError) {
        self.init(paths: [], isFabricFiltered: try tlv.field(filtered).boolean())
        for path in try tlv[pathsTag]?.elements() ?? [] { paths.append(try AttributePath(tlv: path)) }
        for path in try tlv[eventsTag]?.elements() ?? [] { events.append(try EventPath(tlv: path)) }
        for filter in try tlv[filters]?.elements() ?? [] {
            firstEvent = max(firstEvent, try filter.field(1).unsigned())
        }
        for filter in try tlv[versions]?.elements() ?? [] {
            let path = try filter.field(0)
            let cluster = AttributePath(
                endpoint: try EndpointID(tlv: path.field(1)), cluster: try ClusterID(tlv: path.field(2)))
            knownVersions[cluster] = try filter.field(1).unsigned()
        }
    }

    init(_ bytes: [UInt8]) throws(TLVError) {
        try self.init(TLVValue(decoding: bytes), paths: 0, events: 1, filters: 2, filtered: 3, versions: 4)
    }
}

struct SubscribeRequest: Hashable, Sendable {
    var read: ReadRequest
    var keepsOthers: Bool
    /// Seconds.
    var minInterval: UInt16
    var maxInterval: UInt16

    var encoded: [UInt8] {
        message([
            0: .bool(keepsOthers), 1: minInterval.tlv, 2: maxInterval.tlv,
            3: read.paths.isEmpty ? nil : .array(read.paths.map { $0.tlv() }), 4: read.eventsTLV,
            5: read.eventFilterTLV, 7: .bool(read.isFabricFiltered),
        ])
    }

    init(read: ReadRequest, keepsOthers: Bool, minInterval: UInt16, maxInterval: UInt16) {
        self.read = read
        self.keepsOthers = keepsOthers
        self.minInterval = minInterval
        self.maxInterval = maxInterval
    }

    init(_ bytes: [UInt8]) throws(TLVError) {
        let tlv = try TLVValue(decoding: bytes)
        self.init(
            read: try ReadRequest(tlv, paths: 3, events: 4, filters: 5, filtered: 7, versions: 8),
            keepsOthers: try tlv.field(0).boolean(), minInterval: try tlv.field(1).unsigned(),
            maxInterval: try tlv.field(2).unsigned())
    }
}

struct SubscribeResponse: Hashable, Sendable {
    var id: UInt32
    var maxInterval: UInt16

    var encoded: [UInt8] { message([0: id.tlv, 2: maxInterval.tlv]) }

    init(id: UInt32, maxInterval: UInt16) {
        self.id = id
        self.maxInterval = maxInterval
    }

    init(_ bytes: [UInt8]) throws(TLVError) {
        let tlv = try TLVValue(decoding: bytes)
        self.init(id: try tlv.field(0).unsigned(), maxInterval: try tlv.field(2).unsigned())
    }
}

struct ReportData: Hashable, Sendable {
    var subscription: UInt32?
    var items: [AttributeReportItem]
    var events: [EventReport] = []
    var hasMore = false
    var suppressesResponse = false

    var encoded: [UInt8] {
        message([
            0: subscription?.tlv, 1: items.isEmpty ? nil : .array(items.map(\.tlv)),
            2: events.isEmpty ? nil : .array(events.map(\.tlv)), 3: hasMore ? .bool(true) : nil,
            4: suppressesResponse ? .bool(true) : nil,
        ])
    }

    init(subscription: UInt32?, items: [AttributeReportItem]) {
        self.subscription = subscription
        self.items = items
    }

    init(_ bytes: [UInt8]) throws(TLVError) {
        let tlv = try TLVValue(decoding: bytes)
        self.init(subscription: try tlv[0]?.unsigned(), items: [])
        for item in try tlv[1]?.elements() ?? [] { items.append(try AttributeReportItem(tlv: item)) }
        var time: EventTime?
        for item in try tlv[2]?.elements() ?? [] {
            let event = try EventReport(tlv: item, after: time)
            if case .success(let record) = event.result { time = record.time }
            events.append(event)
        }
        hasMore = try tlv[3]?.boolean() ?? false
        suppressesResponse = try tlv[4]?.boolean() ?? false
    }

    /// The bytes of reports a message has room for. An IPv6 datagram that no network splits holds 1280 bytes, and
    /// the headers, the tag and the report's own fields take the rest.
    static let budget = 1100

    /// Shares items and events out between messages, splitting a list that doesn't fit in one.
    static func chunks(
        of items: [AttributeReportItem], events: [EventReport] = [], subscription: UInt32?
    ) -> [ReportData] {
        var chunks = [ReportData(subscription: subscription, items: [])]
        var used = 0
        func makeRoom(for size: Int) {
            if used + size > budget, used > 0 {
                chunks[chunks.count - 1].hasMore = true
                chunks.append(ReportData(subscription: subscription, items: []))
                used = 0
            }
            used += size
        }
        func add(_ item: AttributeReportItem, _ size: Int) {
            makeRoom(for: size)
            chunks[chunks.count - 1].items.append(item)
        }
        for item in items {
            let size = item.tlv.encoded().count
            if size > budget, case .success(.array(let values)) = item.result {
                var part = item
                part.result = .success(.array([]))
                add(part, part.tlv.encoded().count)
                for value in values {
                    part = AttributeReportItem(
                        path: item.path, appends: true, dataVersion: item.dataVersion, result: .success(value))
                    add(part, part.tlv.encoded().count)
                }
            } else {
                add(item, size)
            }
        }
        for event in events {
            makeRoom(for: event.tlv.encoded().count)
            chunks[chunks.count - 1].events.append(event)
        }
        return chunks
    }

    /// Puts split lists back together.
    static func reports(from items: [AttributeReportItem]) -> [AttributeReport] {
        var reports: [AttributeReport] = []
        for item in items {
            if item.appends, let last = reports.last, last.path == item.path,
                case .success(.array(let values)) = last.result, case .success(let value) = item.result
            {
                reports[reports.count - 1].result = .success(.array(values + [value]))
            } else {
                reports.append(
                    AttributeReport(
                        path: item.path, dataVersion: (try? item.result.get()) == nil ? nil : item.dataVersion,
                        result: item.result.mapError(\.status)))
            }
        }
        return reports
    }
}

struct WriteRequest: Hashable, Sendable {
    struct Item: Hashable, Sendable {
        var path: AttributePath
        var appends = false
        var dataVersion: UInt32?
        var value: TLVValue
    }

    var items: [Item]
    var isTimed = false
    var suppressesResponse = false
    var hasMore = false

    var encoded: [UInt8] {
        message([
            0: .bool(suppressesResponse), 1: .bool(isTimed),
            2: .array(
                items.map { .fields([0: $0.dataVersion?.tlv, 1: $0.path.tlv(appends: $0.appends), 2: $0.value]) }),
        ])
    }

    init(items: [Item]) { self.items = items }

    init(_ bytes: [UInt8]) throws(TLVError) {
        let tlv = try TLVValue(decoding: bytes)
        items = []
        for item in try tlv.field(2).elements() {
            let path = try item.field(1)
            items.append(
                Item(
                    path: try AttributePath(tlv: path), appends: path[5] == .null, dataVersion: try item[0]?.unsigned(),
                    value: try item.field(2)))
        }
        suppressesResponse = try tlv[0]?.boolean() ?? false
        isTimed = try tlv.field(1).boolean()
        hasMore = try tlv[3]?.boolean() ?? false
    }
}

struct WriteResponse: Hashable, Sendable {
    var statuses: [AttributeStatus]

    struct AttributeStatus: Hashable, Sendable {
        var path: AttributePath
        /// It is about one item, added to a list.
        var appends = false
        var status: StatusCode
    }

    var encoded: [UInt8] {
        message([0: .array(statuses.map { .fields([0: $0.path.tlv(appends: $0.appends), 1: $0.status.tlv]) })])
    }

    init(statuses: [AttributeStatus]) { self.statuses = statuses }

    init(_ bytes: [UInt8]) throws(TLVError) {
        statuses = []
        for item in try TLVValue(decoding: bytes).field(0).elements() {
            let path = try item.field(0)
            statuses.append(
                AttributeStatus(
                    path: try AttributePath(tlv: path), appends: path[5] == .null,
                    status: try StatusCode(tlv: item.field(1))))
        }
    }
}

struct InvokeRequest: Hashable, Sendable {
    struct Item: Hashable, Sendable {
        var path: CommandPath
        var fields: TLVValue?
        /// Tells the answers apart when there are several commands.
        var reference: UInt16?
    }

    var items: [Item]
    var isTimed = false
    var suppressesResponse = false
    /// Set for a request to a group, whose paths name no endpoint.
    var isForGroup = false

    var encoded: [UInt8] {
        message([
            0: .bool(suppressesResponse), 1: .bool(isTimed),
            2: .array(
                items.map {
                    let path = $0.path
                    let groupPath = TLVValue.path([1: path.cluster.tlv, 2: path.command.tlv])
                    return .fields([0: isForGroup ? groupPath : path.tlv, 1: $0.fields, 2: $0.reference?.tlv])
                }),
        ])
    }

    init(items: [Item], isTimed: Bool = false) {
        self.items = items
        self.isTimed = isTimed
    }

    /// - Parameter endpoint: stands for the one that a request to a group leaves out.
    init(_ bytes: [UInt8], endpoint: EndpointID? = nil) throws(TLVError) {
        let tlv = try TLVValue(decoding: bytes)
        items = []
        for item in try tlv.field(2).elements() {
            items.append(
                Item(
                    path: try CommandPath(tlv: item.field(0), endpoint: endpoint), fields: item[1],
                    reference: try item[2]?.unsigned()))
        }
        suppressesResponse = try tlv.field(0).boolean()
        isTimed = try tlv.field(1).boolean()
    }
}

struct InvokeResponse: Hashable, Sendable {
    struct Item: Hashable, Sendable {
        var path: CommandPath
        /// The response command's fields, or a status.
        var result: Result<TLVValue, StatusCode>
        var reference: UInt16?
    }

    var items: [Item]

    var encoded: [UInt8] {
        message([
            0: .bool(false),
            1: .array(
                items.map { item in
                    switch item.result {
                    case .success(let fields):
                        .fields([0: .fields([0: item.path.tlv, 1: fields, 2: item.reference?.tlv])])
                    case .failure(let status):
                        .fields([1: .fields([0: item.path.tlv, 1: status.tlv, 2: item.reference?.tlv])])
                    }
                }),
        ])
    }

    init(items: [Item]) { self.items = items }

    init(_ bytes: [UInt8]) throws(TLVError) {
        items = []
        for item in try TLVValue(decoding: bytes).field(1).elements() {
            if let command = item[0] {
                items.append(
                    Item(
                        path: try CommandPath(tlv: command.field(0)), result: .success(command[1] ?? .structure([])),
                        reference: try command[2]?.unsigned()))
            } else {
                let status = try item.field(1)
                items.append(
                    Item(
                        path: try CommandPath(tlv: status.field(0)),
                        result: .failure(try StatusCode(tlv: status.field(1))), reference: try status[2]?.unsigned()))
            }
        }
    }
}

extension MessageLayer {
    func send(_ exchange: Exchange, _ opcode: InteractionOpcode, _ payload: [UInt8]) async throws {
        try await send(exchange, protocolID: ProtocolID.interactionModel, opcode: opcode.rawValue, payload: payload)
    }

    func sendStatus(_ status: InteractionStatus, on exchange: Exchange) async throws {
        try await send(exchange, .statusResponse, message([0: status.rawValue.tlv]))
    }

    func sendTimedRequest(milliseconds: UInt16, on exchange: Exchange) async throws {
        try await send(exchange, .timedRequest, message([0: milliseconds.tlv]))
    }

    /// Waits for one of `opcodes`. A status response instead of it is thrown, and so is a failure where a status is
    /// expected.
    func expect(
        _ exchange: Exchange, _ opcodes: InteractionOpcode..., timeout: Duration
    ) async throws -> (opcode: InteractionOpcode, payload: [UInt8]) {
        let message = try await receive(exchange, timeout: timeout)
        guard message.protocolID == ProtocolID.interactionModel,
            let opcode = InteractionOpcode(rawValue: message.opcode)
        else { throw ProtocolError.violation("unexpected message") }
        if opcode == .statusResponse {
            let status = InteractionStatus(rawValue: try TLVValue(decoding: message.payload).field(0).unsigned())
            guard status == .success, opcodes.contains(.statusResponse) else {
                throw MatterError.status(status, clusterCode: nil)
            }
        }
        guard opcodes.contains(opcode) else { throw ProtocolError.violation("unexpected message") }
        return (opcode, message.payload)
    }
}
