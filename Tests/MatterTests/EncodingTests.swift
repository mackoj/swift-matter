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
        #expect(code.passcode.rawValue == 20_202_021)
        #expect(code.discriminator?.rawValue == 3840)
        #expect(code.vendorID == 0xfff1)
        #expect(code.productID == 0x8001)
        #expect(code.qrCode == "MT:-24J042C00KA0648G00")
        #expect(code.manualCode == "34970112332")
        #expect(manual.passcode == code.passcode)
        #expect(manual.discriminator == nil)
        #expect(manual.qrCode == nil)
    }

    /// Digits hold the 4 upper bits of a discriminator only, and may not say who made the device.
    @Test(
        arguments: [
            (3840, 0xfff1, 0x8001, true, true), (3841, 0xfff1, 0x8001, false, true),
            (256, 0xfff1, 0x8001, false, false),
            (3840, 0xfff2, 0x8001, false, true), (3840, nil, nil, true, true),
        ] as [(UInt16, VendorID?, ProductID?, Bool, Bool)])
    func findsTheDeviceOfACode(
        discriminator: UInt16, vendor: VendorID?, product: ProductID?, byQRCode: Bool, byDigits: Bool
    ) throws {
        let node = CommissionableNode(
            discriminator: try Discriminator(discriminator), vendorID: vendor, productID: product, addresses: [])
        #expect(try SetupPayload(code: "MT:-24J042C00KA0648G00").matches(node) == byQRCode)
        #expect(try SetupPayload(code: "3497-011-2332").matches(node) == byDigits)
    }

    @Test func roundTripsALongManualCode() throws {
        // Given
        var payload = SetupPayload(
            passcode: try Passcode(99_999_998), discriminator: try Discriminator(0x923), vendorID: 65_521,
            productID: 32_768, rendezvous: [], flow: .custom)
        #expect(payload.manualCode.count == 21)

        // When
        let read = try SetupPayload(code: payload.manualCode)

        // Then
        #expect(read.manualCode == payload.manualCode)
        payload.discriminator = nil
        #expect(read == payload)
    }

    @Test(
        arguments: [
            ("", .unreadable), ("MT:", .unreadable), ("MT:-24J042C00KA0648G0!", .unreadable), ("MT:00000", .unreadable),
            ("34970112333", .wrongDigit), ("3497011233", .unreadable), ("3497011233a", .unreadable),
            ("٣٤٩٧٠١١٢٣٣٢", .unreadable), ("00000000000", .wrongDigit),
        ] as [(String, SetupCodeError)]) func refusesABadCode(_ code: String, error: SetupCodeError)
    {
        #expect(throws: error) { try SetupPayload(code: code) }
    }

    // From the SDK's `src/setup_payload/tests`: `TestManualCode.cpp`, which computes the check digits, `TestQRCode.cpp`
    // and `TestHelpers.h`.

    /// What the ten codes that start with `digits` say. One check digit is right.
    private func payloads(_ digits: String) -> [SetupPayload] {
        "0123456789".compactMap { try? SetupPayload(code: digits + String($0)) }
    }

    @Test(
        arguments: [
            ("52927623630456200032", 38_728_284, 0x5, 4562, 32), ("40000100000000100001", 1, 0, 1, 1),
            ("0000010000", 1, 0, 0, 0),
        ] as [(String, UInt32, UInt8, UInt16, UInt16)])
    func readsTheSDKsManualCodes(
        _ digits: String, passcode: UInt32, short: UInt8, vendor: UInt16, product: UInt16
    )
        throws
    {
        let payloads = payloads(digits)
        #expect(payloads.count == 1)
        #expect(payloads.first?.passcode.rawValue == passcode)
        #expect(payloads.first?.discriminator == nil)
        let node = CommissionableNode(discriminator: try Discriminator(UInt16(short) << 8 | 1), addresses: [])
        #expect(payloads.first?.matches(node) == true)
        #expect(payloads.first?.vendorID.rawValue == vendor)
        #expect(payloads.first?.productID.rawValue == product)
    }

    /// The SDK reads these, whose passcode is 123456780. Section 5.1.7.1 ends at 99999998.
    @Test(arguments: [
        "63610875354536714526", "2361087535", "63610875350000000000", "0033407535", "63610875350000014526",
        "63610875354536700000",
    ]) func refusesAPasscodeOutOfRange(_ digits: String) {
        #expect(payloads(digits).isEmpty)
    }

    @Test(arguments: [
        "", "24184.2196", "2456", "123456789123456785671", "12749875380", "23456789123456785610", "2327680000",
    ]) func refusesTheSDKsBadManualCodes(_ digits: String) {
        #expect(payloads(digits).isEmpty)
    }

    @Test(
        arguments: [
            (.standard, 0, 0, "2412950753"), (.custom, 0, 0, "64129507530000000000"),
            (.custom, 1, 1, "64129507530000100001"),
            (.custom, 45367, 14526, "64129507534536714526"),
        ] as [(SetupPayload.Flow, UInt16, UInt16, String)])
    func writesTheSDKsManualCodes(flow: SetupPayload.Flow, vendor: UInt16, product: UInt16, digits: String) throws {
        let payload = SetupPayload(
            passcode: try Passcode(12_345_679), discriminator: try Discriminator(2560),
            vendorID: VendorID(rawValue: vendor),
            productID: ProductID(rawValue: product), flow: flow)
        #expect(payload.manualCode.dropLast() == digits)
    }

    @Test func readsAndWritesTheSDKsQRCode() throws {
        let payload = SetupPayload(
            passcode: try Passcode(2048), discriminator: try Discriminator(128), vendorID: 12, productID: 1,
            rendezvous: .softAccessPoint)
        #expect(payload.qrCode == "MT:M5L90MP500K64J00000")
        #expect(try SetupPayload(code: "MT:M5L90MP500K64J00000") == payload)
        // Another alphabet, another length, and several payloads in one code.
        for code in ["MT:M5L90MP500K64J0000 ", "MT:M5L90MP500K64J0000", "MT:M5L90MP500K64J00000*M5L90U.D010K4J00000"] {
            #expect(throws: SetupCodeError.unreadable) { try SetupPayload(code: code) }
        }
    }

    @Test func everySingleDigitErrorIsCaught() {
        let digits = Array("34970112332")
        for index in digits.indices {
            for digit in "0123456789" where digit != digits[index] {
                var wrong = digits
                wrong[index] = digit
                #expect(throws: SetupCodeError.wrongDigit) { try SetupPayload(code: String(wrong)) }
            }
        }
    }

    @Test func aDiscriminatorHas12Bits() throws {
        #expect(try Discriminator(4095).rawValue == 4095)
        #expect(throws: SetupCodeError.discriminatorTooLarge) { try Discriminator(4096) }
    }

    @Test func refusesTrivialPasscodes() {
        for passcode in [0, 11_111_111, 99_999_999, 12_345_678, 87_654_321, 100_000_000] as [UInt32] {
            #expect(throws: SetupCodeError.forbiddenPasscode) { try Passcode(passcode) }
        }
    }
}
