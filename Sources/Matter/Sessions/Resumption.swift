/// What a node keeps of a session, to open the next one with the same peer without certificates or signatures.
struct Resumption: Sendable {
    /// A message that proves that its sender knows the secret.
    enum Proof: String {
        case request = "1"
        case answer = "2"
    }

    /// Names the session to resume, once: each resumption brings a new one.
    var id: [UInt8]
    let secret: [UInt8]
    /// This node's own certificate in that session.
    let certificate: MatterCertificate
    /// The peer, as its certificate described it.
    let node: NodeID
    let authenticatedTags: [UInt32]

    func peer(on fabric: Fabric) -> SessionPeer {
        .node(node, fabric: fabric.index, authenticatedTags: authenticatedTags)
    }

    /// - Parameter random: the number that the initiator picked for this handshake.
    func proof(_ proof: Proof, random: [UInt8], id: [UInt8]) throws -> [UInt8] {
        let key = MatterCrypto.hkdf(secret, salt: random + id, info: "Sigma\(proof.rawValue)_Resume", count: 16)
        // The tag of an empty message.
        return try AESCCM(key: key).seal([], nonce: Array("NCASE_SigmaS\(proof.rawValue)".utf8), authenticating: [])
    }

    func isValid(_ received: [UInt8], of proof: Proof, random: [UInt8], id: [UInt8]) -> Bool {
        guard let expected = try? self.proof(proof, random: random, id: id) else { return false }
        return MatterCrypto.isEqualInConstantTime(received, expected)
    }

    /// The keys of the new session. They follow from the identifier of the request, not from the one that replaces it.
    func sessionKeys(random: [UInt8]) -> SessionKeys {
        SessionKeys(derived: MatterCrypto.hkdf(secret, salt: random + id, info: "SessionResumptionKeys", count: 48))
    }
}
