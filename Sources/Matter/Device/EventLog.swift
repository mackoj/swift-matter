/// The events a device remembers, oldest first.
struct EventLog: Sendable {
    struct Entry: Hashable, Sendable {
        var record: EventRecord
        /// Set for an event that only this fabric may know of.
        var fabric: FabricIndex?
    }

    static let capacity = 64
    /// The greatest size of an event's fields, which must fit in one message.
    static let maximumFieldsSize = 900
    /// How many numbers are set aside each time the device saves its state. They are lost in a restart, which makes the
    /// numbers grow without a save for each event (section 7.14.1.1).
    private static let reserve: UInt64 = 0x1_0000

    private(set) var entries: [Entry] = []
    private(set) var nextNumber: UInt64 = 0
    /// Where the numbers start after a restart.
    private var reservedNumber: UInt64 = 0

    init() {}

    /// Continues the log of an earlier run.
    init(entries: [Entry], nextNumber: UInt64) {
        self.entries = entries
        self.nextNumber = nextNumber
        reservedNumber = nextNumber
    }

    /// The numbers set aside are running out: the state must be saved.
    var needsReserve: Bool { nextNumber &+ Self.reserve / 2 > reservedNumber }

    /// Sets numbers aside, and returns where to start after a restart.
    mutating func reserveNumbers() -> UInt64 {
        reservedNumber = nextNumber &+ Self.reserve
        return reservedNumber
    }

    /// Forgets the oldest of the least important events when there is no room.
    mutating func append(
        _ path: EventPath, _ fields: TLVValue, priority: EventPriority, uptime: UInt64, fabric: FabricIndex?
    ) {
        if entries.count >= Self.capacity, let lowest = entries.map(\.record.priority).min(),
            let oldest = entries.firstIndex(where: { $0.record.priority == lowest })
        {
            entries.remove(at: oldest)
        }
        entries.append(
            Entry(
                record: EventRecord(
                    path: path, number: nextNumber, priority: priority, time: .sinceStart(milliseconds: uptime),
                    fields: fields), fabric: fabric))
        nextNumber &+= 1
    }

    mutating func forget(_ fabric: FabricIndex) { entries.removeAll { $0.fabric == fabric } }

    mutating func forgetEverything() { entries = [] }
}

extension EventLog.Entry {
    var tlv: TLVValue { .fields([0: EventReport(record).tlv, 1: fabric?.tlv]) }

    init(tlv: TLVValue) throws {
        record = try EventReport(tlv: tlv.field(0), after: nil).result.get()
        fabric = try tlv[1].map { value throws(TLVError) in try FabricIndex(tlv: value) }
    }
}
