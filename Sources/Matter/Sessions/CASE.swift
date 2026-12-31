import Crypto

/// Opens a session between two nodes of a fabric, each proving who it is with its certificate (section 4.14.2).
///
/// A request to resume an earlier session gets a full handshake, which the specification allows.
enum CASE {
    private static let timeout = Duration.seconds(30)

    /// What one side signs, and sends encrypted.
    private struct Credentials {
        var certificate: MatterCertificate
        var intermediate: MatterCertificate?
        var signature: [UInt8]

        init(fabric: Fabric, ownKey: [UInt8], peerKey: [UInt8]) throws {
            certificate = fabric.certificate
            intermediate = fabric.intermediate
            signature = try fabric.key.sign(
                Self.toBeSigned(certificate, intermediate, ownKey: ownKey, peerKey: peerKey))
        }

        /// Decrypts and checks what the peer sent.
        init(sealed: [UInt8], key: [UInt8], nonce: String, ownKey: [UInt8], peerKey: [UInt8], fabric: Fabric) throws {
            guard let plain = try AESCCM(key: key).open(sealed, nonce: Array(nonce.utf8), authenticating: []) else {
                throw MatterError.protocolViolation("the handshake does not decrypt")
            }
            let tlv = try TLVValue(decoding: plain)
            certificate = try MatterCertificate(encoded: tlv.field(1).octets())
            intermediate = try tlv[2].map { try MatterCertificate(encoded: $0.octets()) }
            signature = try tlv.field(3).octets(count: 64)
            try MatterCertificate.verify(node: certificate, intermediate: intermediate, root: fabric.root)
            guard certificate.fabricID == fabric.fabricID,
                SigningKey.isValid(
                    signature: signature,
                    of: Self.toBeSigned(certificate, intermediate, ownKey: peerKey, peerKey: ownKey),
                    by: certificate.publicKey)
            else { throw MatterError.invalidCertificate("the peer does not hold its certificate's key") }
        }

        private static func toBeSigned(
            _ certificate: MatterCertificate, _ intermediate: MatterCertificate?, ownKey: [UInt8], peerKey: [UInt8]
        ) -> [UInt8] {
            TLVValue.fields([
                1: .bytes(certificate.encoded), 2: intermediate.map { .bytes($0.encoded) }, 3: .bytes(ownKey),
                4: .bytes(peerKey),
            ]).encoded()
        }

        func sealed(key: [UInt8], nonce: String, resumptionID: [UInt8]? = nil) throws -> [UInt8] {
            let plain = TLVValue.fields([
                1: .bytes(certificate.encoded), 2: intermediate.map { .bytes($0.encoded) }, 3: .bytes(signature),
                4: resumptionID.map { .bytes($0) },
            ])
            return try AESCCM(key: key).seal(plain.encoded(), nonce: Array(nonce.utf8), authenticating: [])
        }

        func peer(on fabric: Fabric) -> SessionPeer {
            .node(certificate.nodeID!, fabric: fabric.index, authenticatedTags: certificate.authenticatedTags)
        }
    }

    private static func sharedSecret(_ key: P256.KeyAgreement.PrivateKey, _ peer: [UInt8]) throws -> [UInt8] {
        let secret = try key.sharedSecretFromKeyAgreement(with: .init(x963Representation: peer))
        // The buffer is copied before the closure returns.
        return unsafe secret.withUnsafeBytes { unsafe Array($0) }
    }

    /// Returns the session's identifier.
    static func initiate(
        to node: NodeID, at address: PeerAddress, fabric: Fabric, on layer: MessageLayer
    ) async throws -> UInt16 {
        let localID = await layer.reserveSessionID()
        let exchange = await layer.openUnsecured(to: address)
        do {
            let random = randomBytes(32)
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let ownKey = Array(ephemeral.publicKey.x963Representation)
            let identityKey = fabric.identityProtectionKey
            let sigma1 = TLVValue.fields([
                1: .bytes(random), 2: .uint(UInt64(localID)),
                3: .bytes(fabric.destinationID(node: node, initiatorRandom: random)), 4: .bytes(ownKey),
                5: layer.parameters.tlv,
            ]).encoded()
            try await layer.send(exchange, .sigma1, sigma1)

            let sigma2 = try await layer.expect(exchange, .sigma2, timeout: timeout)
            let tlv = try TLVValue(decoding: sigma2)
            let peerKey = try tlv.field(3).octets(count: 65)
            let secret = try sharedSecret(ephemeral, peerKey)
            let sigma2Key = MatterCrypto.hkdf(
                secret,
                salt: identityKey + (try tlv.field(1).octets(count: 32)) + peerKey + MatterCrypto.sha256(sigma1),
                info: "Sigma2", count: 16)
            let credentials: Credentials
            do {
                credentials = try Credentials(
                    sealed: tlv.field(4).octets(), key: sigma2Key, nonce: "NCASE_Sigma2N", ownKey: ownKey,
                    peerKey: peerKey, fabric: fabric)
                guard credentials.certificate.nodeID == node else {
                    throw MatterError.invalidCertificate("another node answered")
                }
            } catch {
                try? await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
                throw error
            }

            let sigma3Key = MatterCrypto.hkdf(
                secret, salt: identityKey + MatterCrypto.sha256(sigma1, sigma2), info: "Sigma3", count: 16)
            let own = try Credentials(fabric: fabric, ownKey: ownKey, peerKey: peerKey)
            let sigma3 = TLVValue.fields([1: .bytes(try own.sealed(key: sigma3Key, nonce: "NCASE_Sigma3N"))]).encoded()
            try await layer.send(exchange, .sigma3, sigma3)
            let status = try await layer.expect(exchange, .statusReport, timeout: timeout)
            guard StatusReport(status) == .established else {
                throw MatterError.sessionRefused(code: StatusReport(status)?.code ?? .max)
            }
            let keys = MatterCrypto.hkdf(
                secret, salt: identityKey + MatterCrypto.sha256(sigma1, sigma2, sigma3), info: "SessionKeys", count: 48)
            await layer.add(
                SecureSession(
                    localID: localID, peerID: try tlv.field(2).unsigned(), peer: credentials.peer(on: fabric),
                    localNode: fabric.nodeID, keys: SessionKeys(derived: keys), isInitiator: true,
                    parameters: try SessionParameters(tlv: tlv[5]), address: address))
            await layer.close(exchange)
            return localID
        } catch {
            await layer.release(sessionID: localID)
            await layer.close(exchange)
            throw error
        }
    }

    static func respond(
        to sigma1: [UInt8], exchange: Exchange, fabrics: [Fabric], on layer: MessageLayer
    ) async throws -> UInt16 {
        let localID = await layer.reserveSessionID()
        do {
            let tlv = try TLVValue(decoding: sigma1)
            let random = try tlv.field(1).octets(count: 32)
            let peerID = try tlv.field(2).unsigned(UInt16.self)
            let destination = try tlv.field(3).octets(count: 32)
            let peerKey = try tlv.field(4).octets(count: 65)
            guard (tlv[6] == nil) == (tlv[7] == nil) else {
                throw MatterError.protocolViolation("a resumption identifier without its proof, or the reverse")
            }
            let match = fabrics.first {
                MatterCrypto.isEqualInConstantTime(
                    $0.destinationID(node: $0.nodeID, initiatorRandom: random), destination)
            }
            guard let fabric = match else {
                await layer.release(sessionID: localID)
                try await layer.send(exchange, .statusReport, StatusReport.noSharedRoot.encoded)
                throw MatterError.sessionRefused(code: StatusReport.noSharedRoot.code)
            }

            let ephemeral = P256.KeyAgreement.PrivateKey()
            let ownKey = Array(ephemeral.publicKey.x963Representation)
            let secret = try sharedSecret(ephemeral, peerKey)
            let ownRandom = randomBytes(32)
            let identityKey = fabric.identityProtectionKey
            let sigma2Key = MatterCrypto.hkdf(
                secret, salt: identityKey + ownRandom + ownKey + MatterCrypto.sha256(sigma1), info: "Sigma2", count: 16)
            let own = try Credentials(fabric: fabric, ownKey: ownKey, peerKey: peerKey)
            let sigma2 = TLVValue.fields([
                1: .bytes(ownRandom), 2: .uint(UInt64(localID)), 3: .bytes(ownKey),
                4: .bytes(try own.sealed(key: sigma2Key, nonce: "NCASE_Sigma2N", resumptionID: randomBytes(16))),
                5: layer.parameters.tlv,
            ]).encoded()
            try await layer.send(exchange, .sigma2, sigma2)

            let sigma3 = try await layer.expect(exchange, .sigma3, timeout: timeout)
            let sigma3Key = MatterCrypto.hkdf(
                secret, salt: identityKey + MatterCrypto.sha256(sigma1, sigma2), info: "Sigma3", count: 16)
            let credentials = try Credentials(
                sealed: TLVValue(decoding: sigma3).field(1).octets(), key: sigma3Key, nonce: "NCASE_Sigma3N",
                ownKey: ownKey, peerKey: peerKey, fabric: fabric)
            let keys = MatterCrypto.hkdf(
                secret, salt: identityKey + MatterCrypto.sha256(sigma1, sigma2, sigma3), info: "SessionKeys", count: 48)
            guard let address = await layer.address(of: exchange.session) else { throw MatterError.closed }
            // Ready before the peer learns that it is.
            await layer.add(
                SecureSession(
                    localID: localID, peerID: peerID, peer: credentials.peer(on: fabric), localNode: fabric.nodeID,
                    keys: SessionKeys(derived: keys), isInitiator: false,
                    parameters: try SessionParameters(tlv: tlv[5]), address: address))
            try await layer.send(exchange, .statusReport, StatusReport.established.encoded)
            return localID
        } catch {
            await layer.release(sessionID: localID)
            if case MatterError.sessionRefused = error { throw error }
            try? await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
            throw error
        }
    }
}
