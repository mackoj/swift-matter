/// A node's membership of a fabric: who it is there, how it proves it, and whom it trusts.
///
/// It holds private keys. `encoded()` is for storage that is itself protected.
public struct Fabric: Hashable, Sendable {
    /// The number this node gives the fabric. A controller uses 1.
    public internal(set) var index: FabricIndex
    let root: MatterCertificate
    let intermediate: MatterCertificate?
    let certificate: MatterCertificate
    let key: SigningKey
    /// The Identity Protection Key, before derivation.
    let epochKey: [UInt8]
    /// The vendor of the controller that manages the fabric.
    public internal(set) var vendorID: VendorID
    /// The user's name for the fabric.
    public internal(set) var label: String
    /// What its administrator gave to prove the vendor, for other administrators to check (section 6.4.10).
    var vendorStatement: [UInt8]?
    /// The certificate of who signed the statement, when there is no intermediate certificate.
    var vendorSigner: [UInt8]?

    public let fabricID: FabricID
    public let nodeID: NodeID

    init(
        index: FabricIndex, root: MatterCertificate, intermediate: MatterCertificate?, certificate: MatterCertificate,
        key: SigningKey, epochKey: [UInt8], vendorID: VendorID, label: String = ""
    ) throws(MatterError) {
        try MatterCertificate.verify(node: certificate, intermediate: intermediate, root: root)
        guard certificate.publicKey == key.publicKey, epochKey.count == 16, let fabricID = certificate.fabricID,
            let nodeID = certificate.nodeID
        else { throw .invalidCertificate("the certificate is for another key") }
        self.index = index
        self.root = root
        self.intermediate = intermediate
        self.certificate = certificate
        self.key = key
        self.epochKey = epochKey
        self.vendorID = vendorID
        self.label = label
        self.fabricID = fabricID
        self.nodeID = nodeID
    }

    /// Identifies the fabric in DNS-SD names (section 4.3.2.2).
    public var compressedID: UInt64 { Self.compressedID(rootPublicKey: root.publicKey, fabricID: fabricID) }

    static func compressedID(rootPublicKey: [UInt8], fabricID: FabricID) -> UInt64 {
        UInt64(
            bigEndian: MatterCrypto.hkdf(
                Array(rootPublicKey.dropFirst()), salt: fabricID.rawValue.bigEndianBytes, info: "CompressedFabric",
                count: 8))
    }

    var identityProtectionKey: [UInt8] {
        GroupKey.operationalKey(epochKey: epochKey, compressedFabricID: compressedID)
    }

    /// Tells the node a CASE initiator wants, without naming it (section 4.14.2.4).
    func destinationID(node: NodeID, initiatorRandom: [UInt8]) -> [UInt8] {
        MatterCrypto.hmac(
            key: identityProtectionKey,
            initiatorRandom + root.publicKey + fabricID.rawValue.littleEndianBytes + node.rawValue.littleEndianBytes)
    }

    /// Where the messages to one of the fabric's groups go.
    func multicastAddress(of group: GroupID) -> PeerAddress {
        let id = fabricID.rawValue.bigEndianBytes
        let bytes: [UInt8] = [0xff, 0x35, 0x00, 0x40, 0xfd] + id + [0x00] + group.rawValue.bigEndianBytes
        let parts = stride(from: 0, to: bytes.count, by: 2).map {
            String(UInt16(bigEndian: bytes[$0...$0 + 1]), radix: 16)
        }
        return PeerAddress(host: parts.joined(separator: ":"))
    }

    /// The instance name of one of the fabric's nodes under `_matter._tcp`.
    func instanceName(of node: NodeID) -> String { "\(compressedID.paddedHex)-\(node.rawValue.paddedHex)" }

    // MARK: Storage

    var tlv: TLVValue {
        .fields([
            1: index.tlv, 2: .bytes(root.encoded), 3: intermediate.map { .bytes($0.encoded) },
            4: .bytes(certificate.encoded), 5: .bytes(key.rawRepresentation), 6: .bytes(epochKey),
            7: vendorID.tlv, 8: .string(label), 9: vendorStatement.map { .bytes($0) },
            10: vendorSigner.map { .bytes($0) },
        ])
    }

    init(tlv: TLVValue) throws {
        try self.init(
            index: FabricIndex(tlv: tlv.field(1)), root: MatterCertificate(encoded: tlv.field(2).octets()),
            intermediate: tlv[3].map { try MatterCertificate(encoded: $0.octets()) },
            certificate: MatterCertificate(encoded: tlv.field(4).octets()),
            key: SigningKey(rawRepresentation: tlv.field(5).octets()), epochKey: tlv.field(6).octets(),
            vendorID: VendorID(tlv: tlv.field(7)), label: tlv.field(8).text())
        vendorStatement = try tlv[9]?.octets()
        vendorSigner = try tlv[10]?.octets()
    }
}
