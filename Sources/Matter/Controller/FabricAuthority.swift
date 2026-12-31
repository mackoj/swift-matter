/// A fabric of one's own: the key that signs its nodes' certificates, and the controller's place in it.
///
/// Create it once, keep ``encoded()`` somewhere safe such as the Keychain, and restore it at each launch. Who has it
/// controls every device of the fabric, and without it they have to be reset.
public struct FabricAuthority: Hashable, Sendable {
    let rootKey: SigningKey
    /// 2021-01-01T00:00:00Z. The library reads no clock, and a device without one knows only that it is later than its
    /// firmware.
    private static let start: UInt32 = 662_774_400
    /// The controller's membership.
    public let fabric: Fabric

    /// Creates a fabric.
    ///
    /// - Parameters:
    ///   - fabricID: its identifier, unique with its new root key.
    ///   - controllerID: the controller's node.
    ///   - vendorID: the vendor of the controller. ``VendorID/test`` is for development.
    public init(
        fabricID: FabricID = FabricID(rawValue: .random(in: 1 ... .max)), controllerID: NodeID = .random(),
        vendorID: VendorID
    ) throws {
        rootKey = SigningKey()
        let name = [MatterCertificate.NameAttribute.root(.random(in: 1 ... .max)), .fabric(fabricID)]
        let root = try MatterCertificate.issue(
            subject: name, publicKey: rootKey.publicKey, isAuthority: true, issuer: name, issuerKey: rootKey,
            notBefore: Self.start)
        let key = SigningKey()
        let certificate = try Self.issue(
            node: controllerID, fabricID: fabricID, publicKey: key.publicKey, root: root, rootKey: rootKey)
        fabric = try Fabric(
            index: 1, root: root, intermediate: nil, certificate: certificate, key: key, epochKey: randomBytes(16),
            vendorID: vendorID)
    }

    private static func issue(
        node: NodeID, fabricID: FabricID, publicKey: [UInt8], root: MatterCertificate, rootKey: SigningKey
    ) throws -> MatterCertificate {
        guard node.isOperational else { throw MatterError.invalidCertificate("not an operational node identifier") }
        return try MatterCertificate.issue(
            subject: [.node(node), .fabric(fabricID)], publicKey: publicKey, isAuthority: false, issuer: root.subject,
            issuerKey: rootKey, notBefore: Self.start)
    }

    /// Signs the certificate of a node that joins.
    func issue(node: NodeID, publicKey: [UInt8]) throws -> MatterCertificate {
        try Self.issue(
            node: node, fabricID: fabric.fabricID, publicKey: publicKey, root: fabric.root, rootKey: rootKey)
    }

    /// The bytes to store. They hold private keys.
    public func encoded() -> [UInt8] {
        TLVValue.fields([0: .uint(1), 1: .bytes(rootKey.rawRepresentation), 2: fabric.tlv]).encoded()
    }

    /// Restores what ``encoded()`` returned.
    public init(decoding bytes: [UInt8]) throws(MatterError) {
        do {
            let tlv = try TLVValue(decoding: bytes)
            guard try tlv.field(0).unsigned(UInt8.self) == 1 else { throw MatterError.invalidState }
            rootKey = try SigningKey(rawRepresentation: tlv.field(1).octets())
            fabric = try Fabric(tlv: tlv.field(2))
        } catch {
            throw .invalidState
        }
    }
}
