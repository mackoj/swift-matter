import Testing

@testable import Matter

@Suite struct TLVTests {
    /// The examples of the Matter Core specification, appendix A.12, that use the smallest integer width.
    @Test(arguments: [
        (TLVValue.bool(false), "08"), (.bool(true), "09"), (.int(42), "002a"), (.int(-17), "00ef"),
        (.uint(42), "042a"), (.int(-170000), "02f067fdff"), (.int(40_000_000_000), "0300902f5009000000"),
        (.string("Hello!"), "0c0648656c6c6f21"), (.string("Tschüs"), "0c0754736368c3bc73"),
        (.bytes([0, 1, 2, 3, 4]), "10050001020304"), (.null, "14"), (.float(17.9), "0a33338f41"),
        (.double(17.9), "0b6666666666e63140"), (.structure([]), "1518"), (.array([]), "1618"), (.list([]), "1718"),
        (.fields([0: .int(42), 1: .int(-17)]), "1520002a2001ef18"),
        (.array([.int(0), .int(1), .int(2), .int(3), .int(4)]), "160000000100020003000418"),
        (
            .list([
                TLVElement(tag: .anonymous, value: .int(1)), TLVElement(tag: .context(0), value: .int(42)),
                TLVElement(tag: .anonymous, value: .int(2)), TLVElement(tag: .anonymous, value: .int(3)),
                TLVElement(tag: .context(0), value: .int(-17)),
            ]), "17000120002a000200032000ef18"
        ),
    ]) func matchesSpecificationExample(_ value: TLVValue, _ encoded: String) throws {
        #expect(value.encoded() == hex(encoded))
        #expect(try TLVValue(decoding: hex(encoded)) == value)
    }

    @Test func readsEveryTagForm() throws {
        // Given: common, implicit and fully qualified tags, short and long.
        let members = [
            TLVElement(tag: .common(1), value: .uint(42)), TLVElement(tag: .common(100_000), value: .uint(42)),
            TLVElement(tag: .implicit(2), value: .uint(42)), TLVElement(tag: .implicit(100_000), value: .uint(42)),
            TLVElement(tag: .fullyQualified(vendor: 0xfff1, profile: 0xdeed, tag: 1), value: .uint(42)),
            TLVElement(tag: .fullyQualified(vendor: 0xfff1, profile: 0xdeed, tag: 0xaa55_feed), value: .uint(42)),
        ]

        // Then
        #expect(try TLVValue(decoding: TLVValue.structure(members).encoded()) == .structure(members))
        #expect(
            TLVValue.structure([members[5]]).encoded() == hex("15e4f1ffeddeedfe55aa2a18"))
    }

    @Test func refusesMalformedInput() {
        #expect(throws: TLVError.truncated) { try TLVValue(decoding: []) }
        #expect(throws: TLVError.truncated) { try TLVValue(decoding: hex("1520")) }
        #expect(throws: TLVError.truncated) { try TLVValue(decoding: hex("10ff00")) }
        #expect(throws: TLVError.invalidElement) { try TLVValue(decoding: hex("13ffffffffffffffff")) }
        #expect(throws: TLVError.invalidElement) { try TLVValue(decoding: hex("0c01ff")) }
        #expect(throws: TLVError.invalidElement) { try TLVValue(decoding: hex("18")) }
        #expect(throws: TLVError.trailingBytes) { try TLVValue(decoding: hex("0808")) }
        #expect(throws: TLVError.tooDeep) { try TLVValue(decoding: Array(repeating: 0x15, count: 100_000)) }
    }
}

@Suite struct SetupPayloadTests {
    /// The SDK's example devices: passcode 20202021, discriminator 3840.
    @Test func readsTheCodesOfTheSDKExamples() throws {
        // When
        let code = try SetupPayload(code: "MT:-24J042C00KA0648G00")
        let manual = try SetupPayload(code: "3497-011-2332")

        // Then
        #expect(code.passcode == 20_202_021)
        #expect(code.discriminator == .long(3840))
        #expect(code.vendorID == 0xfff1)
        #expect(code.productID == 0x8001)
        #expect(code.qrCode == "MT:-24J042C00KA0648G00")
        #expect(code.manualCode == "34970112332")
        #expect(manual.passcode == 20_202_021)
        #expect(manual.discriminator == .short(15))
        #expect(manual.discriminator.matches(3840))
    }

    @Test func roundTripsALongManualCode() throws {
        let payload = try SetupPayload(
            passcode: 99_999_998, discriminator: .short(9), vendorID: 65_521, productID: 32_768, rendezvous: [],
            flow: 2)
        #expect(payload.manualCode.count == 21)
        #expect(try SetupPayload(code: payload.manualCode) == payload)
    }

    @Test(arguments: [
        "", "MT:", "MT:-24J042C00KA0648G0!", "34970112333", "3497011233", "3497011233a", "٣٤٩٧٠١١٢٣٣٢", "MT:00000",
        "00000000000",
    ]) func refusesABadCode(_ code: String) {
        #expect(throws: MatterError.invalidSetupCode) { try SetupPayload(code: code) }
    }

    @Test func everySingleDigitErrorIsCaught() {
        let digits = Array("34970112332")
        for index in digits.indices {
            for digit in "0123456789" where digit != digits[index] {
                var wrong = digits
                wrong[index] = digit
                #expect(throws: MatterError.invalidSetupCode) { try SetupPayload(code: String(wrong)) }
            }
        }
    }

    @Test func refusesTrivialPasscodes() {
        for passcode in [0, 11_111_111, 99_999_999, 12_345_678, 87_654_321, 100_000_000] as [UInt32] {
            #expect(!SetupPayload.isValid(passcode: passcode))
        }
    }
}
