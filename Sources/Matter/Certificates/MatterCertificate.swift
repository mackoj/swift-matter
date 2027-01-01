/// An operational certificate in Matter's TLV form (section 6.5): a root (RCAC), an intermediate (ICAC) or a node's
/// (NOC).
///
/// It is a compact X.509 certificate: the signature covers the X.509 form, which `toBeSigned` rebuilds.
public struct MatterCertificate: Hashable, Sendable {
    /// One attribute of a distinguished name.
    public struct NameAttribute: Hashable, Sendable {
        /// A number for what Matter defines, and text for the rest.
        @nonexhaustive
        public enum Value: Hashable, Sendable {
            case text(String, isPrintable: Bool)
            /// A Matter identifier, written in hexadecimal in the X.509 form.
            case identifier(UInt64)
        }

        /// The number Matter gives the attribute type: 1 for a common name, 17 for a node identifier…
        public var type: UInt8
        public var value: Value

        static func node(_ id: NodeID) -> Self { Self(type: 17, value: .identifier(id.rawValue)) }
        static func root(_ id: UInt64) -> Self { Self(type: 20, value: .identifier(id)) }
        static func fabric(_ id: FabricID) -> Self { Self(type: 21, value: .identifier(id.rawValue)) }
        static func authenticatedTag(_ tag: UInt32) -> Self { Self(type: 22, value: .identifier(UInt64(tag))) }
    }

    enum Extension: Hashable, Sendable {
        case basicConstraints(isAuthority: Bool, pathLength: UInt8?)
        /// Bit 0 is `digitalSignature`, bit 5 `keyCertSign` and bit 6 `cRLSign`.
        case keyUsage(UInt16)
        /// 1 is server authentication and 2 client authentication.
        case extendedKeyUsage([UInt8])
        case subjectKeyIdentifier([UInt8])
        case authorityKeyIdentifier([UInt8])
        /// An X.509 extension this version does not know, in DER.
        case future([UInt8])
    }

    /// The encoded certificate, 400 bytes at most.
    public let encoded: [UInt8]
    let serialNumber: [UInt8]
    public let issuer: [NameAttribute]
    public let subject: [NameAttribute]
    /// Seconds since 2000-01-01T00:00:00Z, or zero for no date.
    private let start: UInt32
    /// Seconds since 2000-01-01T00:00:00Z, or zero for a certificate that never expires.
    private let end: UInt32
    /// When it becomes valid, or `nil` when it doesn't say.
    public var notBefore: MatterDate? { start == 0 ? nil : MatterDate(epochSeconds: start) }
    /// When it expires, or `nil` for never.
    public var notAfter: MatterDate? { end == 0 ? nil : MatterDate(epochSeconds: end) }
    public let publicKey: [UInt8]
    let extensions: [Extension]
    let signature: [UInt8]

    public var nodeID: NodeID? { identifier(17).map(NodeID.init(rawValue:)) }
    public var fabricID: FabricID? { identifier(21).map(FabricID.init(rawValue:)) }
    /// The groups of nodes this node says it belongs to, as access control sees them.
    public var authenticatedTags: [UInt32] {
        subject.compactMap {
            if $0.type == 22, case .identifier(let value) = $0.value { UInt32(truncatingIfNeeded: value) } else { nil }
        }
    }

    private func identifier(_ type: UInt8) -> UInt64? {
        subject.lazy.compactMap { if $0.type == type, case .identifier(let id) = $0.value { id } else { nil } }.first
    }

    enum Kind { case root, intermediate, node }

    /// What the subject's identifiers make of the certificate, or `nil` when they do not agree (section 6.5.6.3).
    var kind: Kind? {
        let identities = subject.map(\.type).filter { [17, 18, 19, 20, 23].contains($0) }
        let fabrics = subject.count { $0.type == 21 }
        guard identities.count == 1, fabrics <= 1 else { return nil }
        switch identities[0] {
        case 17: return fabrics == 1 ? .node : nil
        case 19: return authenticatedTags.isEmpty ? .intermediate : nil
        case 20: return authenticatedTags.isEmpty ? .root : nil
        default: return nil
        }
    }

    var subjectKeyIdentifier: [UInt8]? {
        extensions.lazy.compactMap { if case .subjectKeyIdentifier(let id) = $0 { id } else { nil } }.first
    }
    var authorityKeyIdentifier: [UInt8]? {
        extensions.lazy.compactMap { if case .authorityKeyIdentifier(let id) = $0 { id } else { nil } }.first
    }
    private var keyUsage: UInt16 {
        extensions.lazy.compactMap { if case .keyUsage(let usage) = $0 { usage } else { nil } }.first ?? 0
    }
    private var pathLength: UInt8? {
        extensions.lazy.compactMap { if case .basicConstraints(_, let length) = $0 { length } else { nil } }.first
    }
    private var isAuthority: Bool {
        extensions.contains { if case .basicConstraints(true, _) = $0 { true } else { false } }
            && keyUsage & 0x20 != 0
    }
    private var hasUnknownCriticalExtension: Bool {
        extensions.contains {
            guard case .future(let der) = $0 else { return false }
            guard let parts = DER.parse(der[...])?.first?.children, parts.count >= 2 else { return true }
            return Array(parts[1].encoded) == DER.yes
        }
    }

    // MARK: Decoding

    public init(encoded: [UInt8]) throws(MatterError) {
        do throws(TLVError) {
            let tlv = try TLVValue(decoding: encoded)
            guard case .structure = tlv, encoded.count <= 400, try tlv.field(2).unsigned(UInt8.self) == 1,
                try tlv.field(7).unsigned(UInt8.self) == 1, try tlv.field(8).unsigned(UInt8.self) == 1
            else { throw .unexpectedValue }
            self.encoded = encoded
            serialNumber = try tlv.field(1).octets()
            issuer = try Self.name(try tlv.field(3))
            start = try tlv.field(4).unsigned()
            end = try tlv.field(5).unsigned()
            guard end == 0 || start < end else { throw .unexpectedValue }
            subject = try Self.name(try tlv.field(6))
            publicKey = try tlv.field(9).octets(count: 65)
            guard case .list(let members) = try tlv.field(10) else { throw .unexpectedValue }
            var extensions: [Extension] = []
            for member in members { extensions.append(try Self.certificateExtension(member)) }
            self.extensions = extensions
            signature = try tlv.field(11).octets(count: 64)
        } catch {
            throw .invalidCertificate("not a Matter certificate")
        }
    }

    private static func name(_ tlv: TLVValue) throws(TLVError) -> [NameAttribute] {
        guard case .list(let members) = tlv else { throw .unexpectedValue }
        var attributes: [NameAttribute] = []
        for member in members {
            guard case .context(let tag) = member.tag else { throw .unexpectedValue }
            let type = tag & 0x7f
            switch member.value {
            case .uint(let value) where (17...23).contains(type):
                let isValid =
                    switch type {
                    case 17: NodeID(rawValue: value).isOperational
                    case 21: value != 0
                    // A tag has a version, from 1.
                    case 22: value <= UInt32.max && value & 0xffff != 0
                    default: true
                    }
                guard isValid else { throw .unexpectedValue }
                attributes.append(NameAttribute(type: type, value: .identifier(value)))
            case .string(let text) where (1...16).contains(type):
                attributes.append(NameAttribute(type: type, value: .text(text, isPrintable: tag & 0x80 != 0)))
            default: throw .unexpectedValue
            }
        }
        return attributes
    }

    private static func certificateExtension(_ member: TLVElement) throws(TLVError) -> Extension {
        guard case .context(let tag) = member.tag else { throw .unexpectedValue }
        let value = member.value
        switch tag {
        case 1:
            var pathLength: UInt8?
            if let length = value[2] { pathLength = try length.unsigned() }
            return .basicConstraints(isAuthority: try value.field(1).boolean(), pathLength: pathLength)
        case 2: return .keyUsage(try value.unsigned())
        case 3:
            var purposes: [UInt8] = []
            for purpose in try value.elements() { purposes.append(try purpose.unsigned()) }
            return .extendedKeyUsage(purposes)
        case 4: return .subjectKeyIdentifier(try value.octets(count: 20))
        case 5: return .authorityKeyIdentifier(try value.octets(count: 20))
        case 6: return .future(try value.octets())
        default: throw .unexpectedValue
        }
    }

    // MARK: Issuing

    /// Signs a new certificate that never expires.
    ///
    /// - Parameter pathLength: how many authorities may follow, for an authority.
    static func issue(
        subject: [NameAttribute], publicKey: [UInt8], isAuthority: Bool, issuer: [NameAttribute],
        issuerKey: SigningKey, notBefore: UInt32
    ) throws -> MatterCertificate {
        var serial = randomBytes(8)
        serial[0] = serial[0] & 0x7f | 0x40
        func name(_ attributes: [NameAttribute]) -> TLVValue {
            .list(
                attributes.map {
                    switch $0.value {
                    case .identifier(let id): TLVElement(tag: .context($0.type), value: .uint(id))
                    case .text(let text, let isPrintable):
                        TLVElement(tag: .context($0.type | (isPrintable ? 0x80 : 0)), value: .string(text))
                    }
                })
        }
        var extensions = [
            TLVElement(tag: .context(1), value: .fields([1: .bool(isAuthority)])),
            TLVElement(tag: .context(2), value: .uint(isAuthority ? 0x60 : 0x01)),
        ]
        if !isAuthority { extensions.append(TLVElement(tag: .context(3), value: .array([.uint(2), .uint(1)]))) }
        extensions += [
            TLVElement(tag: .context(4), value: .bytes(MatterCrypto.keyIdentifier(of: publicKey))),
            TLVElement(tag: .context(5), value: .bytes(MatterCrypto.keyIdentifier(of: issuerKey.publicKey))),
        ]
        func encode(signature: [UInt8]) -> [UInt8] {
            TLVValue.fields([
                1: .bytes(serial), 2: .uint(1), 3: name(issuer), 4: .uint(UInt64(notBefore)), 5: .uint(0),
                6: name(subject), 7: .uint(1), 8: .uint(1), 9: .bytes(publicKey), 10: .list(extensions),
                11: .bytes(signature),
            ]).encoded()
        }
        // The signature is not part of what is signed: a blank one stands in to build the X.509 form.
        let unsigned = try MatterCertificate(encoded: encode(signature: Array(repeating: 0, count: 64)))
        return try MatterCertificate(encoded: encode(signature: try issuerKey.sign(unsigned.toBeSigned)))
    }

    // MARK: X.509

    /// The `TBSCertificate` of the X.509 form.
    var toBeSigned: [UInt8] {
        let validity = DER.sequence(Self.time(start), Self.time(end))
        return DER.sequence(
            DER.element(0xa0, DER.integer([2])), DER.element(0x02, serialNumber),
            DER.sequence(DER.OID.ecdsaWithSHA256), Self.der(issuer), validity, Self.der(subject),
            DER.publicKeyInfo(publicKey), DER.element(0xa3, DER.element(0x30, extensions.flatMap(Self.der))))
    }

    private static func der(_ name: [NameAttribute]) -> [UInt8] {
        // The X.520 attribute numbers of types 1 to 15.
        let numbers: [UInt8] = [3, 4, 5, 6, 7, 8, 10, 11, 12, 41, 42, 43, 44, 46, 65]
        let domainComponent: [UInt8] = [0x06, 0x0a, 0x09, 0x92, 0x26, 0x89, 0x93, 0xf2, 0x2c, 0x64, 0x01, 0x19]
        return DER.element(
            0x30,
            name.flatMap { attribute -> [UInt8] in
                let oid =
                    switch attribute.type {
                    case 1...15: DER.OID.attribute(numbers[Int(attribute.type) - 1])
                    case 16: domainComponent
                    default: DER.OID.matter(1, attribute.type - 16)
                    }
                let text: [UInt8] =
                    switch attribute.value {
                    case .text(let text, let isPrintable):
                        DER.element(attribute.type == 16 ? 0x16 : isPrintable ? 0x13 : 0x0c, Array(text.utf8))
                    case .identifier(let id):
                        DER.element(
                            0x0c,
                            Array((attribute.type == 22 ? UInt32(truncatingIfNeeded: id).paddedHex : id.paddedHex).utf8)
                        )
                    }
                return DER.set(DER.sequence(oid, text))
            })
    }

    private static func der(_ value: Extension) -> [UInt8] {
        switch value {
        case .basicConstraints(let isAuthority, let pathLength):
            let content = (isAuthority ? DER.yes : []) + (pathLength.map { DER.integer([$0]) } ?? [])
            return DER.sequence(
                DER.OID.certificateExtension(19), DER.yes, DER.octets(DER.element(0x30, content)))
        case .keyUsage(let usage):
            // DER numbers the bits from the left, and drops the trailing zeros.
            var bits: [UInt8] = [0, 0]
            for bit in 0..<16 where usage >> UInt16(bit) & 1 == 1 { bits[bit / 8] |= 0x80 >> UInt8(bit % 8) }
            while bits.last == 0 { bits.removeLast() }
            return DER.sequence(
                DER.OID.certificateExtension(15), DER.yes,
                DER.octets(DER.bitString(bits, unusedBits: UInt8(bits.last?.trailingZeroBitCount ?? 0))))
        case .extendedKeyUsage(let purposes):
            // The object identifiers of purposes 1 to 6.
            let numbers: [UInt8] = [1, 2, 3, 4, 8, 9]
            let known = purposes.filter { (1...6).contains($0) }
            return DER.sequence(
                DER.OID.certificateExtension(37), DER.yes,
                DER.octets(DER.element(0x30, known.flatMap { DER.OID.keyPurpose(numbers[Int($0) - 1]) })))
        case .subjectKeyIdentifier(let id):
            return DER.sequence(DER.OID.certificateExtension(14), DER.octets(DER.octets(id)))
        case .authorityKeyIdentifier(let id):
            return DER.sequence(
                DER.OID.certificateExtension(35), DER.octets(DER.sequence(DER.element(0x80, id))))
        case .future(let der): return der
        }
    }

    /// `UTCTime` until 2049 and `GeneralizedTime` after (RFC 5280, section 4.1.2.5). Zero stands for no date, at either
    /// end, as in the SDK.
    private static func time(_ seconds: UInt32) -> [UInt8] {
        if seconds == 0 { return DER.element(0x18, Array("99991231235959Z".utf8)) }
        // Days to a civil date, counting years from March: http://howardhinnant.github.io/date_algorithms.html
        let days = Int(seconds) / 86400 + 730_425
        let era = days / 146_097
        let dayOfEra = days % 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shifted = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shifted + 2) / 5 + 1
        let month = shifted < 10 ? shifted + 3 : shifted - 9
        let year = era * 400 + yearOfEra + (month <= 2 ? 1 : 0)
        let clock = Int(seconds) % 86400
        func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        let rest = [month, day, clock / 3600, clock / 60 % 60, clock % 60].map(pad).joined() + "Z"
        return year < 2050
            ? DER.element(0x17, Array((pad(year % 100) + rest).utf8)) : DER.element(0x18, Array("\(year)\(rest)".utf8))
    }

    // MARK: Verification

    /// Checks that `node` is a valid operational certificate that chains to `root`, through `intermediate` if there
    /// is one (section 6.5.15).
    ///
    /// Validity dates are not checked: the library reads no clock, and few devices have a reliable one.
    static func verify(
        node: MatterCertificate, intermediate: MatterCertificate?, root: MatterCertificate
    ) throws(MatterError) {
        try root.checkIsAuthority(.root, depth: intermediate == nil ? 0 : 1)
        try root.checkIsSigned(by: root)
        if let intermediate {
            try intermediate.checkIsAuthority(.intermediate, depth: 0)
            try intermediate.checkIsSigned(by: root)
        }
        try node.checkIsSigned(by: intermediate ?? root)
        let purposes = node.extensions.lazy.compactMap {
            if case .extendedKeyUsage(let purposes) = $0 { purposes } else { nil }
        }.first
        guard !node.isAuthority, node.keyUsage & 1 != 0, let purposes, purposes.contains(1), purposes.contains(2),
            !node.hasUnknownCriticalExtension
        else { throw .invalidCertificate("not allowed as a node certificate") }
        guard node.kind == .node, let fabric = node.fabricID else {
            throw .invalidCertificate("no node or fabric identifier")
        }
        for authority in [intermediate, root] {
            if let other = authority?.fabricID, other != fabric {
                throw .invalidCertificate("an authority belongs to another fabric")
            }
        }
    }

    /// Checks a root on its own, before it is trusted.
    func checkIsSelfSignedRoot() throws(MatterError) {
        try checkIsAuthority(.root, depth: 0)
        try checkIsSigned(by: self)
    }

    private func checkIsAuthority(_ kind: Kind, depth: Int) throws(MatterError) {
        guard self.kind == kind, isAuthority, !hasUnknownCriticalExtension, pathLength.map({ Int($0) >= depth }) ?? true
        else {
            throw .invalidCertificate("not allowed as an authority")
        }
    }

    private func checkIsSigned(by authority: MatterCertificate) throws(MatterError) {
        guard issuer == authority.subject, let id = authorityKeyIdentifier, id == authority.subjectKeyIdentifier,
            SigningKey.isValid(signature: signature, of: toBeSigned, by: authority.publicKey)
        else { throw .invalidCertificate("not signed by its issuer") }
    }
}
