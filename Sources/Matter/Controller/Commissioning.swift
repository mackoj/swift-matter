/// The steps a commissioner takes over a session opened with the setup code (section 5.5).
struct Commissioning {
    let client: InteractionClient
    private var isArmed = false

    init(client: InteractionClient) { self.client = client }

    private func invoke<Command: ClusterCommand>(_ command: Command) async throws -> Command.Response {
        try await client.invoke(command, endpoint: 0)
    }

    static func check(
        _ status: GeneralCommissioning.Status, _ message: String?, step: CommissioningStep
    ) throws(CommissioningError) {
        switch (step, status) {
        case (_, .ok): break
        case (.armFailSafe, .busyWithOtherAdmin): throw .busy
        default: throw .refused(step, code: status.rawValue, message: message ?? "")
        }
    }

    private static func check(_ response: OperationalCredentials.FabricResponse) throws(CommissioningError) {
        switch response.status {
        case .ok: break
        case .tableFull: throw .tooManyFabrics
        case .fabricConflict: throw .alreadyAdded
        case let status: throw .refused(.addCertificate, code: status.rawValue, message: response.message ?? "")
        }
    }

    /// Makes the device a node of the fabric. It stays one once `CommissioningComplete` follows.
    mutating func join(_ authority: FabricAuthority, as nodeID: NodeID, policy: AttestationPolicy) async throws {
        let armed = try await invoke(GeneralCommissioning.ArmFailSafe(duration: .seconds(120)))
        try Self.check(armed.status, armed.message, step: .armFailSafe)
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
        let configured = try await invoke(
            GeneralCommissioning.SetRegulatoryConfig(
                location: capability == .outdoor ? .outdoor : .indoor, countryCode: "XX", breadcrumb: 1))
        try Self.check(configured.status, configured.message, step: .setRegulatoryConfiguration)

        let publicKey = try await attest(vendorID: vendorID, productID: productID, policy: policy)

        let certificate = try authority.issue(node: nodeID, publicKey: publicKey)
        let fabric = authority.fabric
        _ = try await invoke(
            OperationalCredentials.AddTrustedRootCertificate(certificate: OctetString(fabric.root.encoded)))
        try Self.check(
            try await invoke(
                OperationalCredentials.AddNOC(
                    certificate: OctetString(certificate.encoded), epochKey: OctetString(fabric.epochKey),
                    administrator: fabric.nodeID, vendorID: fabric.vendorID)))
    }

    /// Checks that the device is genuine, and returns the public key it made for this fabric.
    private func attest(vendorID: VendorID, productID: ProductID, policy: AttestationPolicy) async throws -> [UInt8] {
        guard let session = await client.layer.session(.secure(client.session)) else { throw ProtocolError.closed }
        func certificate(_ type: OperationalCredentials.CertificateType) async throws -> [UInt8] {
            try await invoke(OperationalCredentials.CertificateChainRequest(type: type)).certificate.bytes
        }

        let device = try await certificate(.device)
        let intermediate = try await certificate(.intermediate)
        let nonce = randomBytes(32)
        let attestation = try await invoke(OperationalCredentials.AttestationRequest(nonce: OctetString(nonce)))
        try policy.verify(
            AttestationPolicy.Evidence(
                certificate: device, intermediate: intermediate, elements: attestation.elements.bytes,
                signature: attestation.signature.bytes, nonce: nonce, sessionChallenge: session.attestationChallenge,
                vendorID: vendorID, productID: productID))

        let requestNonce = randomBytes(32)
        let request = try await invoke(OperationalCredentials.CSRRequest(nonce: OctetString(requestNonce)))
        let elements = try TLVValue(decoding: request.elements.bytes)
        guard try elements.field(2).octets() == requestNonce else {
            throw CommissioningError.notGenuine("wrong nonce in the signing request")
        }
        if !policy.allowsUnverifiedDevices {
            guard let key = X509Certificate(der: device)?.publicKey,
                SigningKey.isValid(
                    signature: request.signature.bytes, of: request.elements.bytes + session.attestationChallenge,
                    by: key)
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
        _ = try? await invoke(GeneralCommissioning.ArmFailSafe(duration: .zero))
    }
}
