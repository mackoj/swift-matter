/// Why a setup code can't be used.
@nonexhaustive
public enum SetupCodeError: Error, Hashable, Sendable {
    /// It is neither a Matter QR code nor the 11 or 21 digits of a manual code.
    case unreadable
    /// The check digit doesn't match: a digit was mistyped.
    case wrongDigit
    /// The specification forbids this passcode, such as 12345678.
    case forbiddenPasscode
    /// A discriminator goes up to 4095.
    case discriminatorTooLarge
}

/// What the controller was asking for when a device refused to join.
@nonexhaustive
public enum CommissioningStep: Hashable, Sendable {
    /// To forget everything if the rest fails.
    case armFailSafe
    /// To follow the rules of a place on radio waves.
    case setRegulatoryConfiguration
    /// To take its certificate for the fabric.
    case addCertificate
    /// To keep what was done.
    case complete
}

/// Why a device could not be added. It has then forgotten what was begun, or does after two minutes.
@nonexhaustive
public enum CommissioningError: Error, Hashable, Sendable {
    /// The setup code can't be used.
    case invalidCode(SetupCodeError)
    /// The identifier chosen for the node is not one of a node.
    case invalidNodeID
    /// No device with this code waits to be added. It may be off, on another network, or no longer waiting.
    case noDeviceFound
    /// The device has another passcode.
    case wrongPasscode
    /// The device could not prove that it is a genuine product.
    case notGenuine(String)
    /// The device belongs to this fabric already.
    case alreadyAdded
    /// The device belongs to as many fabrics as it can: it has to leave one first.
    case tooManyFabrics
    /// Another controller is adding the device, or it has too much to do. Try again later.
    case busy
    /// The device stopped answering on the way.
    case noAnswer
    /// The device refused a step, with the code and the words of its own.
    case refused(CommissioningStep, code: UInt8, message: String)
    /// The device sent something the protocol does not allow.
    case invalidResponse(String)
    /// The controller is stopped.
    case notRunning
    /// The task was cancelled.
    case cancelled

    /// The error that an app sees for what stopped the work.
    init(_ error: any Error) {
        switch error {
        case let error as CommissioningError: self = error
        case is CancellationError: self = .cancelled
        case ProtocolError.notRunning: self = .notRunning
        case ProtocolError.timeout, ProtocolError.closed, ProtocolError.notFound:
            self = Task.isCancelled ? .cancelled : .noAnswer
        case ProtocolError.sessionRefused(let code):
            self = code == StatusReport.busy.code ? .busy : .invalidResponse("session refused with code \(code)")
        case MatterError.status(.busy, _): self = .busy
        default: self = .invalidResponse("\(error)")
        }
    }
}

/// Why a node did not do what it was asked.
@nonexhaustive
public enum NodeError: Error, Hashable, Sendable {
    /// The node can't be found, or doesn't answer. It did nothing.
    case unreachable
    /// The node stopped answering once it had been asked. It may have done it: read its state before you ask again.
    case noAnswer
    /// The node doesn't know this controller. It was reset, or removed from the fabric by someone else.
    case notInFabric
    /// The node has too much to do. Try again later.
    case busy
    /// The node said no, with the cluster's own code if it has one.
    case refused(InteractionStatus, clusterCode: UInt8?)
    /// What you ask for doesn't fit a message.
    case tooLarge
    /// The node sent something the protocol does not allow, or a value of another type.
    case invalidResponse(String)
    /// The controller is stopped.
    case notRunning
    /// The task was cancelled.
    case cancelled

    /// - Parameter mayHaveActed: the node had been asked for a change.
    init(_ error: any Error, mayHaveActed: Bool = false) {
        switch error {
        case let error as NodeError: self = error
        case is CancellationError: self = .cancelled
        case ProtocolError.notRunning: self = .notRunning
        case ProtocolError.timeout, ProtocolError.closed, ProtocolError.notFound:
            self = Task.isCancelled ? .cancelled : mayHaveActed ? .noAnswer : .unreachable
        case ProtocolError.tooLarge: self = .tooLarge
        case ProtocolError.sessionRefused(StatusReport.noSharedRoot.code): self = .notInFabric
        case ProtocolError.sessionRefused(StatusReport.busy.code): self = .busy
        case ProtocolError.sessionRefused(let code): self = .invalidResponse("session refused with code \(code)")
        case MatterError.status(let status, let code): self = .refused(status, clusterCode: code)
        default: self = .invalidResponse("\(error)")
        }
    }
}

/// Why ``MatterGroups`` could not do something by itself. What a node refuses is a ``NodeError``.
@nonexhaustive
public enum GroupError: Error, Hashable, Sendable {
    /// Devices keep 16 bytes of UTF-8.
    case nameTooLong
    /// The group was deleted, or made with another ``MatterGroups``.
    case unknownGroup
    /// The command has to be announced first, which a group can't be asked to wait for.
    case needsTimedInteraction
    /// No message can be sent to groups anymore, after 4 billion of them: make another fabric.
    case countersExhausted
}
