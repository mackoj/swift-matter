public import Matter

/// Storage that lasts as long as the test.
///
/// Give the one of a device to another device to see what remains after a restart.
public actor InMemoryStorage: MatterStorage {
    /// What was last saved, or `nil` before the first time.
    public private(set) var bytes: [UInt8]?

    /// Creates an empty storage, or one that holds what an earlier run saved.
    public init(_ bytes: [UInt8]? = nil) { self.bytes = bytes }

    public func load() -> [UInt8]? { bytes }
    public func save(_ bytes: [UInt8]) { self.bytes = bytes }
}
