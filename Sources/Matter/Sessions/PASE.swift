import SPAKE2Plus

/// What a device keeps to check a setup passcode without knowing it (section 3.10).
public struct PasscodeVerifier: Hashable, Sendable {
    let record: SPAKE2Plus.VerifierRecord
    let salt: [UInt8]
    let iterations: UInt32

    /// Derives the verifier of a passcode.
    ///
    /// - Parameters:
    ///   - passcode: the setup passcode.
    ///   - salt: 16 to 32 random bytes, by default new ones.
    ///   - iterations: PBKDF2 rounds, from 1,000 to 100,000.
    public init(passcode: Passcode, salt: [UInt8]? = nil, iterations: UInt32 = 1000) throws {
        let salt = salt ?? randomBytes(32)
        guard Self.isValid(salt: salt, iterations: iterations) else {
            throw ProtocolError.violation("key derivation parameters out of range")
        }
        record = try Self.secret(passcode: passcode, salt: salt, iterations: iterations).verifierRecord()
        self.salt = salt
        self.iterations = iterations
    }

    /// Reads the form an administrator sends in OpenCommissioningWindow: `w0 ‖ L`, 97 bytes.
    init(serialized: [UInt8], salt: [UInt8], iterations: UInt32) throws {
        guard serialized.count == 97, Self.isValid(salt: salt, iterations: iterations) else {
            throw ProtocolError.violation("key derivation parameters out of range")
        }
        record = try SPAKE2Plus.VerifierRecord(w0: Array(serialized[..<32]), l: Array(serialized[32...]))
        self.salt = salt
        self.iterations = iterations
    }

    var serialized: [UInt8] { record.w0 + record.l }

    static func isValid(salt: [UInt8], iterations: UInt32) -> Bool {
        (16...32).contains(salt.count) && (1000...100_000).contains(iterations)
    }

    static func secret(passcode: Passcode, salt: [UInt8], iterations: UInt32) throws -> SPAKE2Plus.ProverSecret {
        let material = try MatterCrypto.pbkdf2(
            password: passcode.rawValue.littleEndianBytes, salt: salt, iterations: Int(iterations), count: 80)
        return try SPAKE2Plus.ProverSecret(w0s: Array(material[..<40]), w1s: Array(material[40...]))
    }
}

/// Opens a session with a setup passcode (section 4.14.1).
enum PASE {
    private static let timeout = Duration.seconds(15)

    private static func parameters(request: [UInt8], response: [UInt8]) -> SPAKE2Plus.Parameters {
        SPAKE2Plus.Parameters(
            context: MatterCrypto.sha256(Array("CHIP PAKE V1 Commissioning".utf8), request, response),
            keySchedule: .draft01)
    }

    /// The commissioner's side. Returns the session's identifier.
    static func initiate(to address: PeerAddress, passcode: Passcode, on layer: MessageLayer) async throws -> UInt16 {
        let localID = await layer.reserveSessionID()
        let exchange = await layer.openUnsecured(to: address)
        do {
            let random = randomBytes(32)
            let request = TLVValue.fields([
                1: .bytes(random), 2: .uint(UInt64(localID)), 3: .uint(0), 4: .bool(false), 5: layer.parameters.tlv,
            ]).encoded()
            try await layer.send(exchange, .pbkdfParamRequest, request)
            let response = try await layer.expect(exchange, .pbkdfParamResponse, timeout: timeout)
            let reply = try TLVValue(decoding: response)
            guard try reply.field(1).octets() == random else {
                throw ProtocolError.violation("the response is for another request")
            }
            let peerID = try reply.field(3).unsigned(UInt16.self)
            let derivation = try reply.field(4)
            let iterations = try derivation.field(1).unsigned(UInt32.self)
            let salt = try derivation.field(2).octets()
            guard PasscodeVerifier.isValid(salt: salt, iterations: iterations) else {
                throw ProtocolError.violation("key derivation parameters out of range")
            }

            let prover = try SPAKE2Plus.Prover(
                secret: PasscodeVerifier.secret(passcode: passcode, salt: salt, iterations: iterations),
                parameters: parameters(request: request, response: response))
            try await layer.send(exchange, .pake1, TLVValue.fields([1: .bytes(prover.share)]).encoded())
            let pake2 = try TLVValue(decoding: await layer.expect(exchange, .pake2, timeout: timeout))
            let confirmation: [UInt8]
            let keys: SessionKeys
            do {
                let result = try prover.finish(
                    share: pake2.field(1).octets(), confirmation: pake2.field(2).octets())
                confirmation = result.confirmation
                keys = SessionKeys(
                    derived: MatterCrypto.hkdf(result.sharedKey, salt: [], info: "SessionKeys", count: 48))
            } catch SPAKE2Plus.Failure.confirmationFailed {
                try await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
                throw CommissioningError.wrongPasscode
            }
            try await layer.send(exchange, .pake3, TLVValue.fields([1: .bytes(confirmation)]).encoded())
            let status = try await layer.expect(exchange, .statusReport, timeout: timeout)
            guard StatusReport(status) == .established else {
                throw ProtocolError.sessionRefused(code: StatusReport(status)?.code ?? .max)
            }
            await layer.add(
                SecureSession(
                    localID: localID, peerID: peerID, peer: .commissioning, localNode: 0, keys: keys,
                    isInitiator: true, parameters: try SessionParameters(tlv: reply[5]), address: address))
            await layer.close(exchange)
            return localID
        } catch {
            await layer.release(sessionID: localID)
            await layer.close(exchange)
            throw error
        }
    }

    /// The device's side. `prepare` is called once the passcode is proven, before the peer can use the session.
    static func respond(
        to request: [UInt8], exchange: Exchange, verifier: PasscodeVerifier, on layer: MessageLayer,
        prepare: @Sendable () async -> Void = {}
    ) async throws -> UInt16 {
        let localID = await layer.reserveSessionID()
        do {
            let tlv = try TLVValue(decoding: request)
            let random = try tlv.field(1).octets(count: 32)
            let peerID = try tlv.field(2).unsigned(UInt16.self)
            guard try tlv.field(3).unsigned(UInt16.self) == 0 else {
                throw ProtocolError.violation("unknown passcode identifier")
            }
            let knowsParameters = try tlv.field(4).boolean()
            let response = TLVValue.fields([
                1: .bytes(random), 2: .bytes(randomBytes(32)), 3: .uint(UInt64(localID)),
                4: knowsParameters
                    ? nil : .fields([1: .uint(UInt64(verifier.iterations)), 2: .bytes(verifier.salt)]),
                5: layer.parameters.tlv,
            ]).encoded()
            try await layer.send(exchange, .pbkdfParamResponse, response)

            let pake1 = try TLVValue(decoding: await layer.expect(exchange, .pake1, timeout: timeout))
            let side = try SPAKE2Plus.Verifier(
                record: verifier.record, parameters: parameters(request: request, response: response))
            let reply = try side.respond(to: pake1.field(1).octets())
            try await layer.send(
                exchange, .pake2, TLVValue.fields([1: .bytes(side.share), 2: .bytes(reply.confirmation)]).encoded())

            let pake3 = try TLVValue(decoding: await layer.expect(exchange, .pake3, timeout: timeout))
            let shared: [UInt8]
            do {
                shared = MatterCrypto.hkdf(
                    try reply.verify(pake3.field(1).octets()), salt: [], info: "SessionKeys", count: 48)
            } catch SPAKE2Plus.Failure.confirmationFailed {
                throw CommissioningError.wrongPasscode
            }
            guard let address = await layer.address(of: exchange.session) else { throw ProtocolError.closed }
            // Ready before the peer learns that it is.
            await layer.add(
                SecureSession(
                    localID: localID, peerID: peerID, peer: .commissioning, localNode: 0,
                    keys: SessionKeys(derived: shared), isInitiator: false,
                    parameters: try SessionParameters(tlv: tlv[5]), address: address))
            await prepare()
            try await layer.send(exchange, .statusReport, StatusReport.established.encoded)
            return localID
        } catch {
            await layer.release(sessionID: localID)
            if case ProtocolError.sessionRefused = error { throw error }
            try? await layer.send(exchange, .statusReport, StatusReport.invalidParameter.encoded)
            throw error
        }
    }
}
