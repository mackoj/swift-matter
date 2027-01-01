/// Why a certificate, a stored state or an address can't be used.
///
/// Each operation has its own errors: ``SetupCodeError``, ``CommissioningError``, ``NodeError``, ``GroupError`` and
/// ``DeviceDescriptionError``.
@nonexhaustive
public enum MatterError: Error, Hashable, Sendable {
    /// A certificate or a chain is not valid.
    case invalidCertificate(String)
    /// Stored state can't be read.
    case invalidState
    /// What a device's own command answers when it refuses, with the cluster's code if it has one. Throw an
    /// ``InteractionStatus`` when there is none.
    case status(InteractionStatus, clusterCode: UInt8?)
    /// The device is stopped.
    case notRunning
    /// This computer has no such address or network.
    case notFound
}

/// What a session or an exchange runs into. Public functions turn it into an error of their own.
enum ProtocolError: Error, Hashable, Sendable {
    /// The peer did not answer in time, after every retransmission.
    case timeout
    /// The session or the exchange was closed.
    case closed
    /// The controller is stopped.
    case notRunning
    /// No address was found for the node.
    case notFound
    /// The peer sent something the protocol does not allow at this point.
    case violation(String)
    /// The peer refused to open a session.
    case sessionRefused(code: UInt16)
    /// The message does not fit a datagram.
    case tooLarge
}
