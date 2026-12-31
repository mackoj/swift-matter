/// The little ASN.1 DER that Matter needs: X.509 certificates, signing requests and CMS signed data.
enum DER {
    struct Node {
        var tag: UInt8
        /// The content, without the header.
        var content: ArraySlice<UInt8>
        /// The whole element, header included: what a signature covers.
        var encoded: ArraySlice<UInt8>

        var children: [Node]? { DER.parse(content) }
        /// A BIT STRING of whole bytes.
        var bits: [UInt8]? { tag == 0x03 && content.first == 0 ? Array(content.dropFirst()) : nil }
    }

    static func parse(_ bytes: ArraySlice<UInt8>) -> [Node]? {
        var nodes: [Node] = []
        var rest = bytes
        while !rest.isEmpty {
            let start = rest.startIndex
            guard rest.count >= 2 else { return nil }
            let tag = rest.removeFirst()
            var length = Int(rest.removeFirst())
            if length >= 0x80 {
                let count = length & 0x7f
                guard (1...4).contains(count), rest.count >= count else { return nil }
                length = Int(UInt64(bigEndian: rest.prefix(count)))
                rest = rest.dropFirst(count)
            }
            guard rest.count >= length else { return nil }
            let end = rest.startIndex + length
            nodes.append(Node(tag: tag, content: rest[..<end], encoded: bytes[start..<end]))
            rest = rest[end...]
        }
        return nodes
    }

    static func element(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        let count = content.count
        let length: [UInt8] =
            count < 0x80
            ? [UInt8(count)]
            : {
                let bytes = Array(UInt32(count).bigEndianBytes.drop { $0 == 0 })
                return [0x80 | UInt8(bytes.count)] + bytes
            }()
        return [tag] + length + content
    }

    static func sequence(_ parts: [UInt8]...) -> [UInt8] { element(0x30, parts.flatMap { $0 }) }
    static func set(_ content: [UInt8]) -> [UInt8] { element(0x31, content) }
    static func octets(_ content: [UInt8]) -> [UInt8] { element(0x04, content) }
    static func bitString(_ content: [UInt8], unusedBits: UInt8 = 0) -> [UInt8] {
        element(0x03, [unusedBits] + content)
    }
    static let yes: [UInt8] = [0x01, 0x01, 0xff]

    /// A non-negative INTEGER from big-endian bytes.
    static func integer(_ bytes: [UInt8]) -> [UInt8] {
        let digits = Array(bytes.drop { $0 == 0 })
        return element(0x02, digits.isEmpty ? [0] : digits[0] & 0x80 != 0 ? [0] + digits : digits)
    }

    enum OID {
        static let ecPublicKey: [UInt8] = [0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01]
        static let prime256v1: [UInt8] = [0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07]
        static let ecdsaWithSHA256: [UInt8] = [0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02]
        static let sha256: [UInt8] = [0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01]
        /// PKCS #7's `data` and `signedData`.
        static let data: [UInt8] = [0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01]
        static let signedData: [UInt8] = [0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02]
        static let commonName: [UInt8] = [0x06, 0x03, 0x55, 0x04, 0x03]
        static let organization: [UInt8] = [0x06, 0x03, 0x55, 0x04, 0x0a]

        /// `id-at-…`, 2.5.4.n.
        static func attribute(_ number: UInt8) -> [UInt8] { [0x06, 0x03, 0x55, 0x04, number] }
        /// `id-ce-…`, 2.5.29.n.
        static func certificateExtension(_ number: UInt8) -> [UInt8] { [0x06, 0x03, 0x55, 0x1d, number] }
        /// `id-kp-…`, 1.3.6.1.5.5.7.3.n.
        static func keyPurpose(_ number: UInt8) -> [UInt8] {
            [0x06, 0x08, 0x2b, 0x06, 0x01, 0x05, 0x05, 0x07, 0x03, number]
        }
        /// The CSA's arc, 1.3.6.1.4.1.37244.arc.n: 1 for operational names and 2 for attestation ones.
        static func matter(_ arc: UInt8, _ number: UInt8) -> [UInt8] {
            [0x06, 0x0a, 0x2b, 0x06, 0x01, 0x04, 0x01, 0x82, 0xa2, 0x7c, arc, number]
        }
    }

    static func publicKeyInfo(_ publicKey: [UInt8]) -> [UInt8] {
        sequence(sequence(OID.ecPublicKey, OID.prime256v1), bitString(publicKey))
    }
}

/// A PKCS #10 request that proves a node holds its new operational key (section 6.4.7).
enum SigningRequest {
    static func encode(key: SigningKey) throws -> [UInt8] {
        let subject = DER.sequence(
            DER.set(DER.sequence(DER.OID.organization, DER.element(0x0c, Array("CSR".utf8)))))
        let info = DER.sequence(
            DER.integer([0]), subject, DER.publicKeyInfo(key.publicKey), DER.element(0xa0, []))
        let signature = try key.sign(info)
        return DER.sequence(
            info, DER.sequence(DER.OID.ecdsaWithSHA256),
            DER.bitString(DER.sequence(DER.integer(Array(signature[..<32])), DER.integer(Array(signature[32...])))))
    }

    /// The public key of a request whose signature is right.
    static func publicKey(of request: [UInt8]) -> [UInt8]? {
        guard let root = DER.parse(request[...]), root.count == 1, let parts = root[0].children, parts.count == 3,
            let info = parts[0].children, info.count >= 3, let keyInfo = info[2].children, keyInfo.count == 2,
            Array(keyInfo[0].content) == DER.OID.ecPublicKey + DER.OID.prime256v1, let key = keyInfo[1].bits,
            let signature = parts[2].bits,
            SigningKey.isValid(derSignature: signature, of: Array(parts[0].encoded), by: key)
        else { return nil }
        return key
    }
}
