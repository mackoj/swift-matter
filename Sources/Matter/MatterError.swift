/// Why an operation failed.
public enum MatterError: Error, Hashable, Sendable {
    /// The peer did not answer in time, after every retransmission.
    case timeout
    /// The session or the endpoint was closed.
    case closed
    /// The peer sent something the protocol does not allow at this point.
    case protocolViolation(String)
    /// A certificate or a chain is not valid.
    case invalidCertificate(String)
    /// The device could not prove that it is a genuine product.
    case attestationFailed(String)
    /// The setup code is wrong.
    case wrongPasscode
    /// The setup code can't be read.
    case invalidSetupCode
    /// The peer refused to open a session.
    case sessionRefused(code: UInt16)
    /// The peer answered an interaction with an error.
    case status(InteractionStatus, clusterCode: UInt8?)
    /// A commissioning step was refused.
    case commissioningFailed(step: String, code: UInt8, message: String)
    /// No address was found for the node.
    case notFound
    /// Stored state can't be read.
    case invalidState
}
