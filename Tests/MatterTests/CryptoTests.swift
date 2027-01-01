import MatterTestCredentials
import Testing

@testable import Matter

@Suite struct CryptoTests {
    @Test func ccmMatchesTheSDKVectors() throws {
        #expect(!ccmVectors.isEmpty)
        for vector in ccmVectors {
            let cipher = AESCCM(key: hex(vector.key))
            let nonce = hex(vector.nonce)
            #expect(
                try cipher.seal(hex(vector.plain), nonce: nonce, authenticating: hex(vector.data)) == hex(vector.sealed)
            )
            #expect(
                try cipher.open(hex(vector.sealed), nonce: nonce, authenticating: hex(vector.data)) == hex(vector.plain)
            )
        }
    }

    @Test func ccmRefusesAnyChange() throws {
        // Given
        let cipher = AESCCM(key: Array(1...16))
        let nonce = Array(repeating: UInt8(7), count: 13)
        let sealed = try cipher.seal([1, 2, 3], nonce: nonce, authenticating: [9])

        // Then
        for index in sealed.indices {
            var damaged = sealed
            damaged[index] ^= 1
            #expect(try cipher.open(damaged, nonce: nonce, authenticating: [9]) == nil)
        }
        #expect(try cipher.open(sealed, nonce: nonce, authenticating: [8]) == nil)
        #expect(try cipher.open([1], nonce: nonce, authenticating: [9]) == nil)
    }

    /// The test vector of the specification's "Operational Discovery" section.
    @Test func compressedFabricIdentifier() {
        let key = hex(
            "044a9f42b1ca4840d37292bbc7f6a7e11e22200c976fc900dbc98a7a383a641cb8254a2e56d4e295a847943b4e3897c4a773e9"
                + "30277b4d9fbede8a052686bfacfa")
        #expect(Fabric.compressedID(rootPublicKey: key, fabricID: 0x2906_C908_D115_D362) == 0x87e1_b004_e235_a130)
    }

    @Test func signingRequestRoundTrips() throws {
        // Given
        let key = SigningKey()
        var request = try SigningRequest.encode(key: key)

        // Then
        #expect(SigningRequest.publicKey(of: request) == key.publicKey)
        request[20] ^= 1
        #expect(SigningRequest.publicKey(of: request) == nil)
    }
}

@Suite struct CertificateTests {
    private func certificate(_ name: String) throws -> MatterCertificate {
        try MatterCertificate(encoded: #require(certificateVectors.first { $0.name == name }).matter)
    }

    @Test func rebuildsTheX509FormOfTheSDKVectors() throws {
        for vector in certificateVectors {
            let certificate = try MatterCertificate(encoded: vector.matter)
            let expected = try #require(DER.parse(vector.x509[...])?.first?.children?.first)
            #expect(certificate.toBeSigned == Array(expected.encoded), "\(vector.name)")
        }
    }

    @Test func verifiesTheSDKChains() throws {
        try MatterCertificate.verify(
            node: certificate("Node01_01"), intermediate: certificate("ICA01"), root: certificate("Root01"))
        try MatterCertificate.verify(
            node: certificate("Node02_01"), intermediate: certificate("ICA02"), root: certificate("Root02"))
        #expect(try certificate("Node01_01").nodeID == 0xDEDE_DEDE_0001_0001)
    }

    @Test func refusesABrokenChain() throws {
        #expect(throws: MatterError.self) {
            try MatterCertificate.verify(
                node: certificate("Node01_01"), intermediate: certificate("ICA02"), root: certificate("Root02"))
        }
        #expect(throws: MatterError.self) {
            try MatterCertificate.verify(node: certificate("Node01_01"), intermediate: nil, root: certificate("Root01"))
        }
        // An authority is not a node.
        #expect(throws: MatterError.self) {
            try MatterCertificate.verify(node: certificate("ICA01"), intermediate: nil, root: certificate("Root01"))
        }
    }

    @Test func refusesTheSDKsBadCertificates() throws {
        #expect(!badCertificateVectors.isEmpty)
        for vector in badCertificateVectors {
            let certificate = try? MatterCertificate(encoded: hex(vector.matter))
            if vector.refusals.contains(.reading) { #expect(certificate == nil, "\(vector.name)") }
            if vector.refusals.contains(.trustAsRoot) {
                #expect((try? certificate?.checkIsSelfSignedRoot()) == nil, "\(vector.name)")
            }
            if vector.refusals.contains(.findingKind) { #expect(certificate?.kind == nil, "\(vector.name)") }
        }
    }

    @Test func issuesAChainThatVerifies() throws {
        // Given
        let rootKey = SigningKey()
        let nodeKey = SigningKey()
        let name = [MatterCertificate.NameAttribute.root(1), .fabric(2)]

        // When
        let root = try MatterCertificate.issue(
            subject: name, publicKey: rootKey.publicKey, isAuthority: true, issuer: name, issuerKey: rootKey,
            notBefore: 0)
        let node = try MatterCertificate.issue(
            subject: [.node(3), .fabric(2), .authenticatedTag(0xabcd_0001)], publicKey: nodeKey.publicKey,
            isAuthority: false, issuer: name, issuerKey: rootKey, notBefore: 0)

        // Then
        try MatterCertificate.verify(node: node, intermediate: nil, root: root)
        #expect(node.nodeID == 3)
        #expect(node.fabricID == 2)
        #expect(node.authenticatedTags == [0xabcd_0001])
        #expect(node.encoded.count <= 400)
    }
}

@Suite struct AttestationTests {
    private func evidence(nonce: [UInt8] = Array(1...32)) async throws -> AttestationPolicy.Evidence {
        let attestation = try MatterTestCredentials.deviceAttestation()
        let elements = TLVValue.fields([1: .bytes(attestation.declaration), 2: .bytes(nonce), 3: .uint(0)]).encoded()
        return AttestationPolicy.Evidence(
            certificate: attestation.certificate, intermediate: attestation.intermediate, elements: elements,
            signature: try await attestation.sign(elements + [42]), nonce: Array(1...32), sessionChallenge: [42],
            vendorID: 0xfff1, productID: 0x8000)
    }

    @Test func acceptsTheSDKTestDevice() async throws {
        try MatterTestCredentials.attestationPolicy.verify(try await evidence())
    }

    /// Exceptions the SDK makes too: a commissioner is told to ignore these fields (section 6.3.1), or could only check
    /// them in the CSA's ledger.
    private static let harmless: Set = [
        "struct_cd_device_type_id_mismatch", "struct_cd_security_info_wrong", "struct_cd_security_level_wrong",
        "struct_cd_version_number_wrong", "struct_cd_cert_id_mismatch",
    ]

    @Test func judgesTheSDKsDevices() throws {
        #expect(!attestationVectors.isEmpty)
        var policy = MatterTestCredentials.attestationPolicy
        policy.declarationSigners.append(hex(vectorDeclarationSigner))
        for vector in attestationVectors {
            // Given
            let nonce = randomBytes(32)
            let elements = TLVValue.fields([1: .bytes(hex(vector.declaration)), 2: .bytes(nonce), 3: .uint(0)])
                .encoded()
            let evidence = AttestationPolicy.Evidence(
                certificate: hex(vector.certificate), intermediate: hex(vector.intermediate), elements: elements,
                signature: try SigningKey(rawRepresentation: hex(vector.key)).sign(elements + [42]), nonce: nonce,
                sessionChallenge: [42], vendorID: 0xfff1, productID: ProductID(rawValue: vector.productID))

            // Then
            let verdict = Result { try policy.verify(evidence) }
            let isAccepted = (try? verdict.get()) != nil
            #expect(
                isAccepted == (vector.isGenuine || Self.harmless.contains(vector.name)), "\(vector.name): \(verdict)")
        }
    }

    @Test func refusesEveryKindOfForgery() async throws {
        // Given
        let policy = MatterTestCredentials.attestationPolicy
        var otherProduct = try await evidence()
        // The declaration covers products 0x8000 to 0x8063.
        otherProduct.productID = 0x8064
        var otherSession = try await evidence()
        otherSession.sessionChallenge = [43]
        var selfSigned = try await evidence()
        selfSigned.intermediate = selfSigned.certificate
        let replayed = try await evidence(nonce: Array(2...33))

        // Then
        for forged in [otherProduct, otherSession, selfSigned, replayed] {
            #expect(throws: CommissioningError.self) { try policy.verify(forged) }
        }
        let genuine = try await evidence()
        #expect(throws: CommissioningError.self) {
            try AttestationPolicy(trustedAuthorities: [], declarationSigners: policy.declarationSigners).verify(genuine)
        }
        #expect(throws: CommissioningError.self) {
            try AttestationPolicy(trustedAuthorities: policy.trustedAuthorities, declarationSigners: []).verify(genuine)
        }
    }
}
