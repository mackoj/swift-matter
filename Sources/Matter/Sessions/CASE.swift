import Crypto

/// Opens a session between two nodes of a fabric, each proving who it is with its certificate (section 4.14.2).
///
/// Two nodes that did so before resume instead: they only prove that they still know the secret of that session. Either
/// can have forgotten it, and then the full handshake takes place.
enum CASE {
    private static let timeout = Duration.seconds(30)

    /// What one side signs, and sends encrypted.
    private struct Credentials {
        var certificate: MatterCertificate
        /// The one the certificate names.
        var node: NodeID
        var intermediate: MatterCertificate?
        var signature: [UInt8]
        /// What the responder will call this session if it is resumed.
        var resumptionID: [UInt8]?

        init(fabric: Fabric, ownKey: [UInt8], peerKey: [UInt8]) throws {
            certificate = fabric.certificate
            node = fabric.nodeID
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
            resumptionID = try tlv[4]?.octets(count: 16)
            try MatterCertificate.verify(node: certificate, intermediate: intermediate, root: fabric.root)
            guard let node = certificate.nodeID else {
                throw MatterError.invalidCertificate("not a node's certificate")
            }
            self.node = node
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
            .node(node, fabric: fabric.index, authenticatedTags: certificate.authenticatedTags)
        }

        func resumption(_ id: [UInt8], secret: [UInt8], on fabric: Fabric) -> Resumption {
            Resumption(
                id: id, secret: secret, certificate: fabric.certificate, node: node,
                authenticatedTags: certificate.authenticatedTags)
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
        let resumption = await layer.resumption(with: node, as: fabric.certificate)
        do {
            let random = randomBytes(32)
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let ownKey = Array(ephemeral.publicKey.x963Representation)
            let identityKey = fabric.identityProtectionKey
            let sigma1 = TLVValue.fields([
                1: .bytes(random), 2: .uint(UInt64(localID)),
                3: .bytes(fabric.destinationID(node: node, initiatorRandom: random)), 4: .bytes(ownKey),
                5: layer.parameters.tlv, 6: resumption.map { .bytes($0.id) },
                7: try resumption.map { .bytes(try $0.proof(.request, random: random, id: $0.id)) },
            ]).encoded()
            try await layer.send(exchange, .sigma1, sigma1)

            let answer = try await layer.expect(
                exchange, anyOf: resumption == nil ? [.sigma2] : [.sigma2, .sigma2Resume], timeout: timeout)
            let sigma2 = answer.payload
            let tlv = try TLVValue(decoding: sigma2)
            if let resumption, answer.isSecureChannel(.sigma2Resume) {
                try await finish(
                    resumption, answer: tlv, random: random, exchange: exchange, localID: localID, address: address,
                    fabric: fabric, on: layer)
                await layer.close(exchange)
                return localID
            }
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
                guard credentials.node == node else {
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
            if let id = credentials.resumptionID {
                await layer.remember(credentials.resumption(id, secret: secret, on: fabric))
            }
            await layer.close(exchange)
            return localID
        } catch {
            // Silence says nothing of what the peer remembers. Any other failure makes the next attempt a full handshake.
            if let resumption, error as? MatterError != .timeout { await layer.forget(resumption) }
            await layer.release(sessionID: localID)
            await layer.close(exchange)
            throw error
        }
    }

    /// Opens the session that the responder agreed to resume.
    private static func finish(
        _ resumption: Resumption, answer: TLVValue, random: [UInt8], exchange: Exchange, localID: UInt16,
        address: PeerAddress, fabric: Fabric, on layer: MessageLayer
    ) async throws {
        let session: SecureSession
        var next = resumption
        do {
            next.id = try answer.field(1).octets(count: 16)
            guard
                resumption.isValid(try answer.field(2).octets(count: 16), of: .answer, random: random, id: next.id)
            else { throw MatterError.protocolViolation("the peer does not know the session it resumes") }
            session = SecureSession(
                localID: localID, peerID: try answer.field(3).unsigned(), peer: resumption.peer(on: fabric),
                localNode: fabric.nodeID, keys: resumption.sessionKeys(random: random), isInitiator: true,
                parameters: try SessionParameters(tlv: answer[4]), address: address)
        } catch {
            try? await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
            throw error
        }
        try await layer.send(exchange, .statusReport, StatusReport.established.encoded)
        await layer.add(session)
        await layer.remember(next)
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
            if let id = try tlv[6]?.octets(count: 16), let proof = try tlv[7]?.octets(count: 16),
                let resumption = await layer.takeResumption(id: id, random: random, proof: proof),
                let fabric = fabrics.first(where: { $0.certificate == resumption.certificate })
            {
                try await resume(
                    resumption, random: random, peerID: peerID, parameters: try SessionParameters(tlv: tlv[5]),
                    exchange: exchange, localID: localID, fabric: fabric, on: layer)
                return localID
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
            let resumptionID = randomBytes(16)
            let identityKey = fabric.identityProtectionKey
            let sigma2Key = MatterCrypto.hkdf(
                secret, salt: identityKey + ownRandom + ownKey + MatterCrypto.sha256(sigma1), info: "Sigma2", count: 16)
            let own = try Credentials(fabric: fabric, ownKey: ownKey, peerKey: peerKey)
            let sigma2 = TLVValue.fields([
                1: .bytes(ownRandom), 2: .uint(UInt64(localID)), 3: .bytes(ownKey),
                4: .bytes(try own.sealed(key: sigma2Key, nonce: "NCASE_Sigma2N", resumptionID: resumptionID)),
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
            await layer.remember(credentials.resumption(resumptionID, secret: secret, on: fabric))
            try await layer.send(exchange, .statusReport, StatusReport.established.encoded)
            return localID
        } catch {
            await layer.release(sessionID: localID)
            if case MatterError.sessionRefused = error { throw error }
            try? await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
            throw error
        }
    }

    /// Agrees to resume, and waits for the initiator to confirm.
    private static func resume(
        _ resumption: Resumption, random: [UInt8], peerID: UInt16, parameters: SessionParameters, exchange: Exchange,
        localID: UInt16, fabric: Fabric, on layer: MessageLayer
    ) async throws {
        guard let address = await layer.address(of: exchange.session) else { throw MatterError.closed }
        var next = resumption
        next.id = randomBytes(16)
        let answer = TLVValue.fields([
            1: .bytes(next.id), 2: .bytes(try resumption.proof(.answer, random: random, id: next.id)),
            3: .uint(UInt64(localID)), 4: layer.parameters.tlv,
        ])
        // Ready before the confirmation, as the initiator's first request can follow it at once. Who doesn't know the
        // secret can't use the session.
        await layer.add(
            SecureSession(
                localID: localID, peerID: peerID, peer: resumption.peer(on: fabric), localNode: fabric.nodeID,
                keys: resumption.sessionKeys(random: random), isInitiator: false, parameters: parameters,
                address: address))
        do {
            try await layer.send(exchange, .sigma2Resume, answer.encoded())
            let status = StatusReport(try await layer.expect(exchange, .statusReport, timeout: timeout))
            guard status == .established else { throw MatterError.sessionRefused(code: status?.code ?? .max) }
        } catch {
            await layer.closeSession(localID)
            throw error
        }
        await layer.remember(next)
    }
}
