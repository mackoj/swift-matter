import Testing

@testable import Matter

/// The commands that the library itself sends. Their fields used to be written by hand, and have to stay the same.
@Suite("Protocol clusters")
struct ProtocolClusterTests {
    private static let key = OctetString([UInt8](repeating: 7, count: 16))

    @Test(arguments: [
        (
            GeneralCommissioning.ArmFailSafe(duration: .seconds(120)).tlv,
            TLVValue.fields([0: .uint(120), 1: .uint(0)])
        ),
        (
            GeneralCommissioning.SetRegulatoryConfig(location: .outdoor, countryCode: "XX", breadcrumb: 1).tlv,
            .fields([0: .uint(1), 1: .string("XX"), 2: .uint(1)])
        ),
        (
            OperationalCredentials.AddNOC(
                certificate: OctetString([1]), epochKey: key, administrator: 5, vendorID: .test
            ).tlv,
            .fields([0: .bytes([1]), 2: .bytes(key.bytes), 3: .uint(5), 4: .uint(0xfff1)])
        ),
        (OperationalCredentials.CSRRequest(nonce: key).tlv, .fields([0: .bytes(key.bytes)])),
        (
            GroupKeyManagement.KeySetWrite(
                keySet: .init(keySetID: 3, epochKey0: key, epochStartTime0: EpochMicroseconds(rawValue: 1))
            ).tlv,
            .fields([
                0: .fields([
                    0: .uint(3), 1: .uint(0), 2: .bytes(key.bytes), 3: .uint(1), 4: .null, 5: .null, 6: .null,
                    7: .null,
                ])
            ])
        ),
        (
            AdministratorCommissioning.OpenCommissioningWindow(
                duration: .seconds(180), verifier: key, discriminator: 9, iterations: 1000, salt: key
            ).tlv,
            .fields([0: .uint(180), 1: .bytes(key.bytes), 2: .uint(9), 3: .uint(1000), 4: .bytes(key.bytes)])
        ),
    ])
    func theFieldsStayTheSame(command: TLVValue, fields: TLVValue) {
        #expect(command == fields)
    }

    /// The description says that the words are always there, but a refusal matters more than they do.
    @Test func aRefusalNeedsNoWords() throws {
        let response = try GeneralCommissioning.ArmFailSafeResponse(tlv: .fields([0: .uint(1)]))
        #expect(throws: CommissioningError.refused(.armFailSafe, code: 1, message: "")) {
            try Commissioning.check(response.status, response.message, step: .armFailSafe)
        }
        #expect(throws: CommissioningError.busy) {
            try Commissioning.check(.busyWithOtherAdmin, nil, step: .armFailSafe)
        }
    }

    @Test func aStatusIsANumber() throws {
        #expect(InteractionStatus.notFound.tlv == .uint(0x8b))
        #expect(try InteractionStatus(tlv: .uint(0x8b)) == .notFound)
    }
}
