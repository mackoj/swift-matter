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

        try check(device.isWellFormed(as: .device), "malformed device certificate")
        try check(intermediate.isWellFormed(as: .intermediate), "malformed intermediate certificate")
        try check(device.isSigned(by: intermediate), "the device certificate is not signed by its intermediate")
        let root = trustedAuthorities.lazy.compactMap { X509Certificate(der: $0) }
            .first { intermediate.isSigned(by: $0) }
        guard let root else { throw .attestationFailed("no trusted authority signed the intermediate certificate") }
        guard let vendorID = device.vendorID, let productID = device.productID else {
            throw .attestationFailed("the device certificate names no product")
        }
        try check(
            intermediate.vendorID == vendorID
                && (intermediate.productID == nil || intermediate.productID == productID)
                && (root.vendorID == nil || root.vendorID == vendorID) && root.productID == nil,
            "the certificates are for different products")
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
        // The key everybody has certifies nothing.
        try check(
            signer.subjectKeyIdentifier != CertificationDeclaration.testSigner || !declaration.isOfficial,
            "a test key signed an official certification declaration")
        try check(
            declaration.vendorID == evidence.vendorID && declaration.productIDs.contains(evidence.productID),
            "the certification declaration is for another product")
        // A product sold under another brand keeps the certificates of its origin.
        if let origin = declaration.origin {
            try check(
                origin.vendorID == vendorID && origin.productID == productID,
                "the certification declaration names another certificate origin")
        } else {
            try check(
                declaration.vendorID == vendorID && declaration.productIDs.contains(productID),
                "the device certificate is for another product")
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
    enum Role { case device, intermediate }

    private struct Extension {
        var isCritical: Bool
        var content: DER.Node
    }

    let publicKey: [UInt8]
    let vendorID: VendorID?
    let productID: ProductID?
    let subjectKeyIdentifier: [UInt8]?
    private let authorityKeyIdentifier: [UInt8]?
    private let basicConstraints: Extension?
    private let keyUsage: Extension?
    private let hasCriticalKeyIdentifier: Bool
    private let notBefore: String
    private let notAfter: String
    private let subject: [UInt8]
    private let issuer: [UInt8]
    private let toBeSigned: [UInt8]
    private let signature: [UInt8]

    init?(der: [UInt8]) {
        guard let root = DER.parse(der[...]), root.count == 1, let parts = root[0].children, parts.count == 3,
            // Version 3 is written 2.
            let body = parts[0].children, body.count >= 8, Array(body[0].encoded) == [0xa0, 0x03, 0x02, 0x01, 0x02],
            let keyInfo = body[6].children, keyInfo.count == 2,
            Array(keyInfo[0].content) == DER.OID.ecPublicKey + DER.OID.prime256v1, let key = keyInfo[1].bits,
            Array(parts[1].content) == DER.OID.ecdsaWithSHA256, let signature = parts[2].bits,
            let dates = body[4].children, dates.count == 2, let notBefore = Self.time(dates[0]),
            let notAfter = Self.time(dates[1]), let product = Self.product(body[5]),
            let list = body.last?.children?.first?.children
        else { return nil }
        publicKey = key
        toBeSigned = Array(parts[0].encoded)
        self.signature = signature
        self.notBefore = notBefore
        self.notAfter = notAfter
        issuer = Array(body[3].encoded)
        subject = Array(body[5].encoded)
        vendorID = product.vendor.map(VendorID.init(rawValue:))
        productID = product.product.map(ProductID.init(rawValue:))

        var extensions: [[UInt8]: Extension] = [:]
        for node in list {
            guard let fields = node.children, let oid = fields.first, let value = fields.last,
                let content = DER.parse(value.content)?.first
            else { continue }
            let new = Extension(isCritical: fields.count == 3 && Array(fields[1].encoded) == DER.yes, content: content)
            guard extensions.updateValue(new, forKey: Array(oid.encoded)) == nil else { return nil }
        }
        basicConstraints = extensions[DER.OID.certificateExtension(19)]
        keyUsage = extensions[DER.OID.certificateExtension(15)]
        let subjectKey = extensions[DER.OID.certificateExtension(14)]
        let authorityKey = extensions[DER.OID.certificateExtension(35)]
        subjectKeyIdentifier = subjectKey.map { Array($0.content.content) }
        authorityKeyIdentifier = authorityKey?.content.children?.first { $0.tag == 0x80 }.map { Array($0.content) }
        hasCriticalKeyIdentifier = [subjectKey, authorityKey].contains { $0?.isCritical == true }
    }

    /// `YYYYMMDDHHMMSSZ`, which sorts by date, from either of the types of RFC 5280, section 4.1.2.5.
    private static func time(_ node: DER.Node) -> String? {
        let text = String(decoding: node.content, as: UTF8.self)
        return switch node.tag {
        case 0x17: (text < "50" ? "20" : "19") + text
        case 0x18: text
        default: nil
        }
    }

    /// The vendor and product a name is for, or `nil` when it is ambiguous (section 6.2.2.2).
    private static func product(_ name: DER.Node) -> (vendor: UInt16?, product: UInt16?)? {
        var vendor: UInt16?
        var product: UInt16?
        var fallback: (vendor: UInt16?, product: UInt16?) = (nil, nil)
        let attributes = name.children?.flatMap { $0.children ?? [] }.compactMap(\.children) ?? []
        for attribute in attributes where attribute.count == 2 {
            let text = attribute[1].content
            switch Array(attribute[0].encoded) {
            case DER.OID.matter(2, 1):
                guard vendor == nil, let number = number(text) else { return nil }
                vendor = number
            case DER.OID.matter(2, 2):
                guard product == nil, let number = number(text) else { return nil }
                product = number
            // They may be in the common name instead, as in `ACME Mvid:FFF1 Mpid:8000`.
            case DER.OID.commonName where fallback == (nil, nil):
                guard let first = number(after: "Mvid:", in: text), let second = number(after: "Mpid:", in: text) else {
                    return nil
                }
                fallback = (first, second)
            default: break
            }
        }
        return vendor == nil && product == nil ? fallback : (vendor, product)
    }

    /// Four hexadecimal digits, in upper case.
    private static func number(_ text: ArraySlice<UInt8>) -> UInt16? {
        let digits = String(decoding: text, as: UTF8.self)
        guard text.count == 4, digits.allSatisfy({ ("0"..."9").contains($0) || ("A"..."F").contains($0) }) else {
            return nil
        }
        return UInt16(digits, radix: 16)
    }

    /// The first number after `prefix`: `.some(nil)` without the prefix, and `nil` when no number follows it.
    private static func number(after prefix: String, in text: ArraySlice<UInt8>) -> UInt16?? {
        var isPresent = false
        for start in text.indices where text[start...].starts(with: prefix.utf8) {
            isPresent = true
            if let number = number(text[start...].dropFirst(prefix.utf8.count).prefix(4)) { return .some(number) }
        }
        return isPresent ? nil : .some(nil)
    }

    private var isAuthority: Bool {
        basicConstraints?.content.children?.first.map { Array($0.encoded) == DER.yes } ?? false
    }

    /// Whether the certificate has the extensions of sections 6.2.2.3 and 6.2.2.4.
    func isWellFormed(as role: Role) -> Bool {
        guard let basicConstraints, basicConstraints.isCritical, let keyUsage, keyUsage.isCritical,
            keyUsage.content.tag == 0x03, let usage = keyUsage.content.content.dropFirst().first,
            subjectKeyIdentifier?.count == 20, authorityKeyIdentifier?.count == 20, !hasCriticalKeyIdentifier
        else { return false }
        let hasOneByte = keyUsage.content.content.count == 2
        switch role {
        // Nothing but `digitalSignature`.
        case .device:
            // DER leaves the default out, yet not every issuer does.
            let isPlain = basicConstraints.content.content.isEmpty || basicConstraints.content.content == [1, 1, 0]
            return isPlain && hasOneByte && usage == 0x80
        // No authority below it; `keyCertSign` and `cRLSign`, and perhaps `digitalSignature`.
        case .intermediate:
            return Array(basicConstraints.content.content) == DER.yes + DER.integer([0]) && hasOneByte
                && usage | 0x80 == 0x86
        }
    }

    /// Whether `authority` issued the certificate, while it was valid itself. The library reads no clock, to tell
    /// whether they still are.
    func isSigned(by authority: X509Certificate) -> Bool {
        authority.isAuthority && issuer == authority.subject && authorityKeyIdentifier != nil
            && authorityKeyIdentifier == authority.subjectKeyIdentifier
            && authority.notBefore <= notBefore && notBefore <= authority.notAfter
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
    let isOfficial: Bool

    /// The key identifier of `Chip-Test-CD-Cert`, whose private key the SDK publishes.
    static let testSigner: [UInt8] = [
        0x62, 0xfa, 0x82, 0x33, 0x59, 0xac, 0xfa, 0xa9, 0x96, 0x3e, 0x1c, 0xfa, 0x14, 0x0a, 0xdd, 0xf5, 0x04, 0xf3,
        0x71, 0x60,
    ]

    init?(message: [UInt8]) {
        // ContentInfo { signedData, [0] SignedData { version, digests, { data, [0] content }, { SignerInfo } } }
        let version = DER.integer([3])
        guard let info = DER.parse(message[...])?.first?.children, info.count == 2,
            Array(info[0].encoded) == DER.OID.signedData, let signedData = info[1].children?.first?.children,
            signedData.count == 4, Array(signedData[0].encoded) == version,
            signedData[1].children?.first?.children?.first.map({ Array($0.encoded) }) == DER.OID.sha256,
            let wrapped = signedData[2].children, wrapped.count == 2, Array(wrapped[0].encoded) == DER.OID.data,
            let content = wrapped[1].children?.first,
            let signer = signedData[3].children?.first?.children, signer.count == 5,
            Array(signer[0].encoded) == version, signer[1].tag == 0x80,
            signer[2].children?.first.map({ Array($0.encoded) }) == DER.OID.sha256,
            signer[3].children?.first.map({ Array($0.encoded) }) == DER.OID.ecdsaWithSHA256
        else { return nil }
        self.content = Array(content.content)
        signerKeyIdentifier = Array(signer[1].content)
        signature = Array(signer[4].content)
        do {
            let tlv = try TLVValue(decoding: self.content)
            // The format, the certification type and the length of the certificate's number are set. The device type,
            // the security fields and the version are only there: a commissioner ignores them (section 6.3.1).
            let type = try tlv.field(8).unsigned(UInt8.self)
            guard try tlv.field(0).unsigned(UInt16.self) == 1, type <= 2, try tlv.field(4).text().utf8.count == 19,
                (tlv[9] == nil) == (tlv[10] == nil)
            else { return nil }
            _ = try (tlv.field(3).unsigned(UInt32.self), tlv.field(5).unsigned(UInt8.self))
            _ = try (tlv.field(6).unsigned(UInt16.self), tlv.field(7).unsigned(UInt16.self))
            isOfficial = type == 2
            vendorID = try VendorID(tlv: tlv.field(1))
            productIDs = try tlv.field(2).elements().map { try ProductID(tlv: $0) }
            if let vendor = tlv[9], let product = tlv[10] {
                origin = (try VendorID(tlv: vendor), try ProductID(tlv: product))
            } else {
                origin = nil
            }
            authorizedAuthorities = try tlv[11]?.elements().map { try $0.octets(count: 20) }
        } catch {
            return nil
        }
    }
}
