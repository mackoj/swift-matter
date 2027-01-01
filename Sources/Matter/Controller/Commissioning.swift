enum GeneralCommissioning: Cluster {
    static let id: ClusterID = 0x0030
    static let breadcrumb = Attribute<UInt64>(0x0000)
    static let locationCapability = Attribute<UInt8>(0x0003)
}

enum OperationalCredentials: Cluster {
    static let id: ClusterID = 0x003e
    static let currentFabricIndex = Attribute<FabricIndex>(0x0005)
}

/// The steps a commissioner takes over a session opened with the setup code (section 5.5).
struct Commissioning {
    let client: InteractionClient
    private var isArmed = false

    init(client: InteractionClient) { self.client = client }

    private static let general = GeneralCommissioning.id
    private static let credentials = OperationalCredentials.id

    private func invoke(_ cluster: ClusterID, _ command: CommandID, _ fields: TLVValue) async throws -> TLVValue? {
        try await client.invoke(
            CommandPath(endpoint: 0, cluster: cluster, command: command), fields: fields, isTimed: false)
    }

    /// Reads the status that a commissioning response starts with.
    static func check(_ response: TLVValue?, step: CommissioningStep) throws {
        guard let response else { throw ProtocolError.violation("no response") }
        let code = try response.field(0).unsigned(UInt8.self)
        guard code == 0 else {
            // Its text is in field 1 for General Commissioning and in field 2 for Operational Credentials.
            let message = (try? response[1]?.text()) ?? (try? response[2]?.text()) ?? ""
            switch (step, code) {
            case (.armFailSafe, CommissioningCode.busyWithOtherAdministrator.rawValue): throw CommissioningError.busy
            case (.addCertificate, CredentialStatus.tableFull.rawValue): throw CommissioningError.tooManyFabrics
            case (.addCertificate, CredentialStatus.fabricConflict.rawValue): throw CommissioningError.alreadyAdded
            default: throw CommissioningError.refused(step, code: code, message: message)
            }
        }
    }

    /// Makes the device a node of the fabric. It stays one once `CommissioningComplete` follows.
    mutating func join(_ authority: FabricAuthority, as nodeID: NodeID, policy: AttestationPolicy) async throws {
        try Self.check(
            try await invoke(Self.general, 0x00, .fields([0: .uint(120), 1: .uint(0)])), step: .armFailSafe)
        isArmed = true

        let capabilities = GeneralCommissioning.locationCapability
        let reports = try await client.read([
            AttributePath(BasicInformation.vendorID, endpoint: 0),
            AttributePath(BasicInformation.productID, endpoint: 0),
            AttributePath(capabilities, endpoint: 0),
        ])
        // The reports come in any order.
        func value<C: Cluster, T>(of attribute: Attribute<C, T>) throws -> T {
            guard let report = reports.first(where: { $0.path == AttributePath(attribute, endpoint: 0) }) else {
                throw ProtocolError.violation("missing attribute")
            }
            return try report.value()
        }
        let vendorID = try value(of: BasicInformation.vendorID)
        let productID = try value(of: BasicInformation.productID)
        let capability = try value(of: capabilities)
        // A device made for one location only accepts that one. Others are told they are indoors.
        let location: UInt64 = capability == 1 ? 1 : 0
        try Self.check(
            try await invoke(Self.general, 0x02, .fields([0: .uint(location), 1: .string("XX"), 2: .uint(1)])),
            step: .setRegulatoryConfiguration)

        let publicKey = try await attest(vendorID: vendorID, productID: productID, policy: policy)

        let certificate = try authority.issue(node: nodeID, publicKey: publicKey)
        let fabric = authority.fabric
        _ = try await invoke(Self.credentials, 0x0b, .fields([0: .bytes(fabric.root.encoded)]))
        try Self.check(
            try await invoke(
                Self.credentials, 0x06,
                .fields([
                    0: .bytes(certificate.encoded), 2: .bytes(fabric.epochKey), 3: fabric.nodeID.tlv,
                    4: fabric.vendorID.tlv,
                ])), step: .addCertificate)
    }

    /// Checks that the device is genuine, and returns the public key it made for this fabric.
    private func attest(vendorID: VendorID, productID: ProductID, policy: AttestationPolicy) async throws -> [UInt8] {
        guard let session = await client.layer.session(.secure(client.session)) else { throw ProtocolError.closed }
        func certificate(_ type: UInt64) async throws -> [UInt8] {
            guard let response = try await invoke(Self.credentials, 0x02, .fields([0: .uint(type)])) else {
                throw ProtocolError.violation("no certificate")
            }
            return try response.field(0).octets()
        }
        func signed(_ command: CommandID, nonce: [UInt8]) async throws -> (elements: [UInt8], signature: [UInt8]) {
            guard let response = try await invoke(Self.credentials, command, .fields([0: .bytes(nonce)])) else {
                throw ProtocolError.violation("no response")
            }
            return (try response.field(0).octets(), try response.field(1).octets())
        }

        let device = try await certificate(1)
        let intermediate = try await certificate(2)
        let nonce = randomBytes(32)
        let attestation = try await signed(0x00, nonce: nonce)
        try policy.verify(
            AttestationPolicy.Evidence(
                certificate: device, intermediate: intermediate, elements: attestation.elements,
                signature: attestation.signature, nonce: nonce, sessionChallenge: session.attestationChallenge,
                vendorID: vendorID, productID: productID))

        let requestNonce = randomBytes(32)
        let request = try await signed(0x04, nonce: requestNonce)
        let elements = try TLVValue(decoding: request.elements)
        guard try elements.field(2).octets() == requestNonce else {
            throw CommissioningError.notGenuine("wrong nonce in the signing request")
        }
        if !policy.allowsUnverifiedDevices {
            guard let key = X509Certificate(der: device)?.publicKey,
                SigningKey.isValid(
                    signature: request.signature, of: request.elements + session.attestationChallenge, by: key)
            else { throw CommissioningError.notGenuine("wrong signature of the signing request") }
        }
        guard let publicKey = SigningRequest.publicKey(of: try elements.field(1).octets()) else {
            throw CommissioningError.notGenuine("invalid signing request")
        }
        return publicKey
    }

    /// Expires the fail-safe, so that the device forgets what was done.
    func abandon() async {
        guard isArmed else { return }
        _ = try? await invoke(Self.general, 0x00, .fields([0: .uint(0), 1: .uint(0)]))
    }
}
