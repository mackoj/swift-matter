import Crypto
import CryptoExtras

/// The primitives of the Matter Core specification, chapter 3, on byte arrays.
enum MatterCrypto {
    static func sha256(_ parts: [UInt8]...) -> [UInt8] {
        var hash = SHA256()
        for part in parts { hash.update(data: part) }
        return Array(hash.finalize())
    }

    /// The subject and authority key identifiers of a public key (RFC 5280, section 4.2.1.2, method 1).
    static func keyIdentifier(of publicKey: [UInt8]) -> [UInt8] {
        Array(Insecure.SHA1.hash(data: publicKey))
    }

    static func hmac(key: [UInt8], _ message: [UInt8]) -> [UInt8] {
        Array(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: key)))
    }

    static func hkdf(_ input: [UInt8], salt: [UInt8], info: String, count: Int) -> [UInt8] {
        hkdf(SymmetricKey(data: input), salt: salt, info: info, count: count)
    }

    static func hkdf(_ input: SymmetricKey, salt: [UInt8], info: String, count: Int) -> [UInt8] {
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: input, salt: salt, info: Array(info.utf8), outputByteCount: count)
        return bytes(of: key)
    }

    static func pbkdf2(password: [UInt8], salt: [UInt8], iterations: Int, count: Int) throws -> [UInt8] {
        // Matter's minimum of 1,000 rounds is below the library's own; the setup code's secrecy rests on SPAKE2+.
        bytes(
            of: try KDF.Insecure.PBKDF2.deriveKey(
                from: password, salt: salt, using: .sha256, outputByteCount: count,
                unsafeUncheckedRounds: iterations))
    }

    static func bytes(of key: SymmetricKey) -> [UInt8] {
        // The buffer is copied before the closure returns.
        unsafe key.withUnsafeBytes { unsafe Array($0) }
    }

    static func isEqualInConstantTime(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        a.count == b.count && zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// AES-128-CCM with a 13-byte nonce and a 16-byte tag (NIST SP 800-38C), Matter's message protection.
///
/// CryptoKit and swift-crypto have no CCM. It is CBC-MAC and CTR, and swift-crypto has both.
struct AESCCM: Sendable {
    static let tagCount = 16
    static let nonceCount = 13
    private let key: SymmetricKey

    init(key: [UInt8]) { self.key = SymmetricKey(data: key) }

    /// Returns the ciphertext followed by the tag.
    func seal(_ plaintext: [UInt8], nonce: [UInt8], authenticating data: [UInt8]) throws -> [UInt8] {
        let mac = try mac(plaintext, nonce: nonce, data: data)
        // Counter block 0 encrypts the tag, and the message starts at block 1.
        let stream = try AES._CTR.encrypt(mac + plaintext, using: key, nonce: counter(nonce))
        return Array(stream.dropFirst(Self.tagCount)) + Array(stream.prefix(Self.tagCount))
    }

    /// Returns `nil` when the tag is wrong.
    func open(_ sealed: [UInt8], nonce: [UInt8], authenticating data: [UInt8]) throws -> [UInt8]? {
        guard sealed.count >= Self.tagCount else { return nil }
        let stream = try AES._CTR.decrypt(
            Array(sealed.suffix(Self.tagCount)) + Array(sealed.dropLast(Self.tagCount)), using: key,
            nonce: counter(nonce))
        let tag = Array(stream.prefix(Self.tagCount))
        let plaintext = Array(stream.dropFirst(Self.tagCount))
        let expected = try mac(plaintext, nonce: nonce, data: data)
        return MatterCrypto.isEqualInConstantTime(tag, expected) ? plaintext : nil
    }

    /// Hides or reveals the header of a message: encryption alone, as CCM does for the text.
    func maskingHeader(_ bytes: [UInt8], nonce: [UInt8]) throws -> [UInt8] {
        let blank = [UInt8](repeating: 0, count: Self.tagCount)
        return Array(try AES._CTR.encrypt(blank + bytes, using: key, nonce: counter(nonce)).dropFirst(Self.tagCount))
    }

    /// Flags (a two-byte length field), nonce, and a zero counter.
    private func counter(_ nonce: [UInt8]) throws -> AES._CTR.Nonce {
        guard nonce.count == Self.nonceCount else { throw MatterError.protocolViolation("wrong nonce") }
        return try AES._CTR.Nonce(nonceBytes: [1] + nonce + [0, 0])
    }

    private func mac(_ message: [UInt8], nonce: [UInt8], data: [UInt8]) throws -> [UInt8] {
        // The lengths CCM can write with a 13-byte nonce.
        guard message.count <= 0xffff, data.count < 0xff00 else {
            throw MatterError.protocolViolation("message too large")
        }
        let flags: UInt8 = (data.isEmpty ? 0 : 0x40) | UInt8((Self.tagCount - 2) / 2) << 3 | 1
        var blocks = [flags] + nonce + UInt16(message.count).bigEndianBytes
        if !data.isEmpty { blocks += Self.padded(UInt16(data.count).bigEndianBytes + data) }
        blocks += Self.padded(message)
        let zero = try AES._CBC.IV(ivBytes: Array(repeating: UInt8(0), count: 16))
        return Array(try AES._CBC.encrypt(blocks, using: key, iv: zero, noPadding: true).suffix(16))
    }

    private static func padded(_ bytes: [UInt8]) -> [UInt8] {
        bytes + Array(repeating: 0, count: (16 - bytes.count % 16) % 16)
    }
}

/// A P-256 signing key pair: a node's operational key, a certificate authority's or a device's attestation key.
public struct SigningKey: Hashable, Sendable {
    private let key: P256.Signing.PrivateKey

    public init() { key = P256.Signing.PrivateKey() }

    /// Reads the 32 bytes of ``rawRepresentation``.
    public init(rawRepresentation: [UInt8]) throws {
        key = try P256.Signing.PrivateKey(rawRepresentation: rawRepresentation)
    }

    /// The secret itself: store it encrypted.
    public var rawRepresentation: [UInt8] { Array(key.rawRepresentation) }

    /// An uncompressed point, 65 bytes.
    public var publicKey: [UInt8] { Array(key.publicKey.x963Representation) }

    /// `r ‖ s`, 64 bytes.
    func sign(_ message: [UInt8]) throws -> [UInt8] {
        Array(try key.signature(for: message).rawRepresentation)
    }

    static func isValid(signature: [UInt8], of message: [UInt8], by publicKey: [UInt8]) -> Bool {
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey),
            let signature = try? P256.Signing.ECDSASignature(rawRepresentation: signature)
        else { return false }
        return key.isValidSignature(signature, for: message)
    }

    static func isValid(derSignature: [UInt8], of message: [UInt8], by publicKey: [UInt8]) -> Bool {
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey),
            let signature = try? P256.Signing.ECDSASignature(derRepresentation: derSignature)
        else { return false }
        return key.isValidSignature(signature, for: message)
    }

    public static func == (a: SigningKey, b: SigningKey) -> Bool {
        MatterCrypto.isEqualInConstantTime(a.rawRepresentation, b.rawRepresentation)
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(publicKey) }
}
