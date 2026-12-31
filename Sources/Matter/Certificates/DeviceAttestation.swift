/// A device's proof that it is a genuine product (section 6.2): its certificates, its key, and the CSA's declaration
/// that the product is certified.
public struct DeviceAttestation: Sendable {
    /// The Device Attestation Certificate, in DER.
    public var certificate: [UInt8]
    /// The Product Attestation Intermediate certificate, in DER.
    public var intermediate: [UInt8]
    /// The Certification Declaration, a CMS message.
    public var declaration: [UInt8]
    /// Signs with the certificate's private key, which may stay in a secure element. Returns `r ‖ s`, 64 bytes.
    public var sign: @Sendable ([UInt8]) async throws -> [UInt8]

    public init(
        certificate: [UInt8], intermediate: [UInt8], declaration: [UInt8],
        sign: @escaping @Sendable ([UInt8]) async throws -> [UInt8]
    ) {
        self.certificate = certificate
        self.intermediate = intermediate
        self.declaration = declaration
        self.sign = sign
    }

    public init(certificate: [UInt8], intermediate: [UInt8], declaration: [UInt8], key: SigningKey) {
        self.init(certificate: certificate, intermediate: intermediate, declaration: declaration) { message in
            try key.sign(message)
        }
    }
}

/// How strictly a controller checks a device's attestation while commissioning it.
public struct AttestationPolicy: Hashable, Sendable {
    /// Trusted Product Attestation Authority certificates, in DER. The CSA publishes them in its Distributed
    /// Compliance Ledger.
    public var trustedAuthorities: [[UInt8]]
    /// The certificates that sign Certification Declarations, in DER.
    public var declarationSigners: [[UInt8]]
    /// Whether to go on with a device that proves nothing. Such a device may be a counterfeit.
    public var allowsUnverifiedDevices: Bool

    /// - Parameters:
    ///   - trustedAuthorities: Product Attestation Authority certificates, in DER.
    ///   - declarationSigners: certificates that sign Certification Declarations, in DER.
    public init(trustedAuthorities: [[UInt8]], declarationSigners: [[UInt8]]) {
        self.trustedAuthorities = trustedAuthorities
        self.declarationSigners = declarationSigners
        allowsUnverifiedDevices = false
    }

    /// Accepts any device: for development, or when the user takes the risk.
    public static let acceptAnyDevice: AttestationPolicy = {
        var policy = AttestationPolicy(trustedAuthorities: [], declarationSigners: [])
        policy.allowsUnverifiedDevices = true
        return policy
    }()

    /// Everything a device sent to prove itself.
    struct Evidence {
        var certificate: [UInt8]
        var intermediate: [UInt8]
        /// The signed TLV, which holds the declaration and the nonce.
        var elements: [UInt8]
        var signature: [UInt8]
        var nonce: [UInt8]
        var sessionChallenge: [UInt8]
        var vendorID: VendorID
        var productID: ProductID
    }

    /// The checks of section 6.2.3.1.
    func verify(_ evidence: Evidence) throws(MatterError) {
        if allowsUnverifiedDevices { return }
        func check(_ condition: Bool, _ reason: String) throws(MatterError) {
            if !condition { throw .attestationFailed(reason) }
        }
        guard let device = X509Certificate(der: evidence.certificate),
            let intermediate = X509Certificate(der: evidence.intermediate)
        else { throw .attestationFailed("unreadable certificate") }

        try check(!device.isAuthority && intermediate.isAuthority, "wrong kind of certificate")
        try check(device.isSigned(by: intermediate), "the device certificate is not signed by its intermediate")
        let root = trustedAuthorities.lazy.compactMap { X509Certificate(der: $0) }
            .first { intermediate.isSigned(by: $0) }
        guard let root else { throw .attestationFailed("no trusted authority signed the intermediate certificate") }
        try check(
            device.vendorID == evidence.vendorID && device.productID == evidence.productID
                && intermediate.vendorID == device.vendorID
                && (intermediate.productID == nil || intermediate.productID == device.productID)
                && (root.vendorID == nil || root.vendorID == device.vendorID),
            "the certificates are for another product")
        try check(
            SigningKey.isValid(
                signature: evidence.signature, of: evidence.elements + evidence.sessionChallenge,
                by: device.publicKey),
            "wrong signature")

        guard let elements = try? TLVValue(decoding: evidence.elements), let message = try? elements[1]?.octets(),
            let declaration = CertificationDeclaration(message: message)
        else { throw .attestationFailed("unreadable certification declaration") }
        try check((try? elements[2]?.octets()) == evidence.nonce, "wrong nonce")
        let signer = declarationSigners.lazy.compactMap { X509Certificate(der: $0) }
            .first { $0.subjectKeyIdentifier == declaration.signerKeyIdentifier }
        guard let signer else { throw .attestationFailed("unknown signer of the certification declaration") }
        try check(
            SigningKey.isValid(
                derSignature: declaration.signature, of: declaration.content, by: signer.publicKey),
            "the certification declaration is forged")
        try check(
            declaration.vendorID == evidence.vendorID && declaration.productIDs.contains(evidence.productID),
            "the certification declaration is for another product")
        if let origin = declaration.origin {
            try check(
                origin.vendorID == device.vendorID && origin.productID == device.productID,
                "the certification declaration names another certificate origin")
        }
        if let authorities = declaration.authorizedAuthorities {
            try check(
                root.subjectKeyIdentifier.map(authorities.contains) ?? false,
                "the certification declaration does not allow this authority")
        }
    }
}

/// The parts of an X.509 attestation certificate that Matter checks.
struct X509Certificate {
    let publicKey: [UInt8]
    let vendorID: VendorID?
    let productID: ProductID?
    let isAuthority: Bool
    let subjectKeyIdentifier: [UInt8]?
    private let authorityKeyIdentifier: [UInt8]?
    private let subject: [UInt8]
    private let issuer: [UInt8]
    private let toBeSigned: [UInt8]
    private let signature: [UInt8]

    init?(der: [UInt8]) {
        guard let root = DER.parse(der[...]), root.count == 1, let parts = root[0].children, parts.count == 3,
            let body = parts[0].children, body.count >= 7, let keyInfo = body[6].children, keyInfo.count == 2,
            Array(keyInfo[0].content) == DER.OID.ecPublicKey + DER.OID.prime256v1, let key = keyInfo[1].bits,
            Array(parts[1].content) == DER.OID.ecdsaWithSHA256, let signature = parts[2].bits
        else { return nil }
        publicKey = key
        toBeSigned = Array(parts[0].encoded)
        self.signature = signature
        issuer = Array(body[3].encoded)
        subject = Array(body[5].encoded)

        let names = body[5].children?.flatMap { $0.children ?? [] }.compactMap(\.children) ?? []
        func identifier(_ number: UInt8, prefix: String) -> UInt16? {
            for name in names where name.count == 2 {
                let text = String(decoding: name[1].content, as: UTF8.self)
                if Array(name[0].encoded) == DER.OID.matter(2, number) { return UInt16(text, radix: 16) }
                // The fallback writes them in the common name, as in `ACME Mvid:FFF1 Mpid:8000` (section 6.2.2.2).
                if Array(name[0].encoded) == DER.OID.commonName, let start = Self.end(of: prefix, in: text) {
                    return UInt16(text[start...].prefix(4), radix: 16)
                }
            }
            return nil
        }
        vendorID = identifier(1, prefix: "Mvid:").map(VendorID.init(rawValue:))
        productID = identifier(2, prefix: "Mpid:").map(ProductID.init(rawValue:))

        var isAuthority = false
        var subjectKey: [UInt8]?
        var authorityKey: [UInt8]?
        for node in body.last?.children?.first?.children ?? [] {
            guard let fields = node.children, let oid = fields.first, let value = fields.last,
                let content = DER.parse(value.content)?.first
            else { continue }
            switch Array(oid.encoded) {
            case DER.OID.certificateExtension(19):
                isAuthority = content.children?.first.map { Array($0.encoded) == DER.yes } ?? false
            case DER.OID.certificateExtension(14): subjectKey = Array(content.content)
            case DER.OID.certificateExtension(35):
                authorityKey = content.children?.first { $0.tag == 0x80 }.map { Array($0.content) }
            default: break
            }
        }
        self.isAuthority = isAuthority
        subjectKeyIdentifier = subjectKey
        authorityKeyIdentifier = authorityKey
    }

    private static func end(of prefix: String, in text: String) -> String.Index? {
        text.indices.first { text[$0...].hasPrefix(prefix) }.map { text.index($0, offsetBy: prefix.count) }
    }

    func isSigned(by authority: X509Certificate) -> Bool {
        authority.isAuthority && issuer == authority.subject && authorityKeyIdentifier != nil
            && authorityKeyIdentifier == authority.subjectKeyIdentifier
            && SigningKey.isValid(derSignature: signature, of: toBeSigned, by: authority.publicKey)
    }
}

/// The CSA's statement that a product is certified (section 6.3), a CMS message that holds TLV.
struct CertificationDeclaration {
    let content: [UInt8]
    let signature: [UInt8]
    let signerKeyIdentifier: [UInt8]
    let vendorID: VendorID
    let productIDs: [ProductID]
    let origin: (vendorID: VendorID, productID: ProductID)?
    let authorizedAuthorities: [[UInt8]]?

    init?(message: [UInt8]) {
        // ContentInfo { signedData, [0] SignedData { version, digests, { data, [0] content }, { SignerInfo } } }
        guard let signedData = DER.parse(message[...])?.first?.children?.last?.children?.first?.children,
            signedData.count == 4, let content = signedData[2].children?.last?.children?.first,
            let signer = signedData[3].children?.first?.children, signer.count == 5, signer[1].tag == 0x80
        else { return nil }
        self.content = Array(content.content)
        signerKeyIdentifier = Array(signer[1].content)
        signature = Array(signer[4].content)
        do {
            let tlv = try TLVValue(decoding: self.content)
            vendorID = try VendorID(tlv: tlv.field(1))
            productIDs = try tlv.field(2).elements().map { try ProductID(tlv: $0) }
            if let vendor = tlv[9], let product = tlv[10] {
                origin = (try VendorID(tlv: vendor), try ProductID(tlv: product))
            } else {
                origin = nil
            }
            authorizedAuthorities = try tlv[11]?.elements().map { try $0.octets() }
        } catch {
            return nil
        }
    }
}
