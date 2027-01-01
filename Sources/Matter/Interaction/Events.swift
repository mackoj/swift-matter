/// Names events to read or follow. A part left out stands for every one.
public struct EventPath: Hashable, Sendable {
    public var endpoint: EndpointID?
    public var cluster: ClusterID?
    public var event: EventID?
    /// For a subscription: the node reports the event at once, rather than with its next report.
    public var isUrgent: Bool

    public init(
        endpoint: EndpointID? = nil, cluster: ClusterID? = nil, event: EventID? = nil, isUrgent: Bool = true
    ) {
        self.endpoint = endpoint
        self.cluster = cluster
        self.event = event
        self.isUrgent = isUrgent
    }

    init<Event: ClusterEvent>(_ event: Event.Type, endpoint: EndpointID? = nil) {
        self.init(endpoint: endpoint, cluster: Event.Cluster.id, event: Event.id)
    }

    /// Names a kind of event, of every endpoint by default: `.event(BasicInformation.StartUp.self, endpoint: 0)`.
    public static func event<Event: ClusterEvent>(_ event: Event.Type, endpoint: EndpointID? = nil) -> EventPath {
        EventPath(event, endpoint: endpoint)
    }

    var tlv: TLVValue {
        .path([1: endpoint?.tlv, 2: cluster?.tlv, 3: event?.tlv, 4: isUrgent ? .bool(true) : nil])
    }

    init(tlv: TLVValue) throws(TLVError) {
        self.init(isUrgent: try tlv[4]?.boolean() ?? false)
        if let value = tlv[1] { endpoint = try EndpointID(tlv: value) }
        if let value = tlv[2] { cluster = try ClusterID(tlv: value) }
        if let value = tlv[3] { event = try EventID(tlv: value) }
    }

    /// Whether a path that may have wildcards includes a complete one.
    func covers(_ path: EventPath) -> Bool {
        (endpoint == nil || endpoint == path.endpoint) && (cluster == nil || cluster == path.cluster)
            && (event == nil || event == path.event)
    }
}

/// How long a node remembers an event: it forgets the least important first (section 7.14.1.3).
public enum EventPriority: UInt8, Hashable, Sendable, Comparable {
    case debug = 0
    case info = 1
    case critical = 2

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// When an event happened, as the node can tell.
@nonexhaustive
public enum EventTime: Hashable, Sendable {
    /// How long after the node started, to a millisecond. The events of two runs are in the order of their numbers, not of
    /// this.
    case sinceStart(Duration)
    /// From a node that knows the date, to a millisecond.
    case date(MatterDate)
}

/// Something that happened on a node.
public struct EventRecord: Hashable, Sendable {
    /// Every part is set.
    public var path: EventPath
    /// Greater than that of every earlier event of the node, even before a restart.
    public var number: UInt64
    public var priority: EventPriority
    public var time: EventTime
    public var fields: TLVValue

    /// The event, with its fields.
    public func value<Event: ClusterEvent>(as type: Event.Type = Event.self) throws(NodeError) -> Event {
        do { return try Event(tlv: fields) } catch { throw NodeError(error) }
    }
}

/// An event, or why a node refuses to tell the events of a path.
public struct EventReport: Hashable, Sendable {
    public var path: EventPath
    public var result: Result<EventRecord, InteractionStatus>

    init(_ record: EventRecord) {
        path = record.path
        result = .success(record)
    }

    init(path: EventPath, failure: InteractionStatus) {
        self.path = path
        result = .failure(failure)
    }

    var tlv: TLVValue {
        switch result {
        case .success(let record):
            let (date, uptime): (UInt64?, UInt64?) =
                switch record.time {
                case .date(let date): (.milliseconds(of: date.since1970), nil)
                case .sinceStart(let uptime): (nil, .milliseconds(of: uptime))
                }
            return .fields([
                1: .fields([
                    0: path.tlv, 1: record.number.tlv, 2: record.priority.rawValue.tlv, 3: date?.tlv, 4: uptime?.tlv,
                    7: record.fields,
                ])
            ])
        case .failure(let status): return .fields([0: .fields([0: path.tlv, 1: StatusCode(status).tlv])])
        }
    }

    /// - Parameter previous: the time of the event before it in the message, which a time can be relative to.
    init(tlv: TLVValue, after previous: EventTime?) throws(TLVError) {
        guard let data = tlv[1] else {
            let status = try tlv.field(0)
            self.init(
                path: try EventPath(tlv: status.field(0)), failure: try StatusCode(tlv: status.field(1)).status)
            return
        }
        func milliseconds(_ value: TLVValue) throws(TLVError) -> Duration {
            guard let count = Int64(exactly: try value.unsigned(UInt64.self)) else { throw .unexpectedValue }
            return .milliseconds(count)
        }
        func sum(_ start: Duration, _ delta: TLVValue) throws(TLVError) -> Duration {
            let (sum, overflows) = UInt64.milliseconds(of: start).addingReportingOverflow(try delta.unsigned())
            guard !overflows, let sum = Int64(exactly: sum) else { throw .unexpectedValue }
            return .milliseconds(sum)
        }
        let time: EventTime
        if let date = data[3] {
            time = .date(MatterDate(since1970: try milliseconds(date)))
        } else if let uptime = data[4] {
            time = .sinceStart(try milliseconds(uptime))
        } else if let delta = data[5], case .date(let start)? = previous {
            time = .date(MatterDate(since1970: try sum(start.since1970, delta)))
        } else if let delta = data[6], case .sinceStart(let start)? = previous {
            time = .sinceStart(try sum(start, delta))
        } else {
            throw .unexpectedValue
        }
        guard let priority = EventPriority(rawValue: try data.field(2).unsigned()) else { throw .unexpectedValue }
        self.init(
            EventRecord(
                path: try EventPath(tlv: data.field(0)), number: try data.field(1).unsigned(), priority: priority,
                time: time, fields: data[7] ?? .structure([])))
    }
}

extension UInt64 {
    /// Zero for a negative duration.
    static func milliseconds(of duration: Duration) -> UInt64 {
        let (seconds, attoseconds) = duration.components
        return UInt64(clamping: seconds) * 1000 + UInt64(clamping: attoseconds / 1_000_000_000_000_000)
    }
}
