import Testing

@testable import Matter

/// The SDK's vectors: `TestChipCryptoPAL.cpp`, `TestGroup_*`. The third is the specification's example.
@Suite struct GroupKeyTests {
    @Test(
        arguments: [
            (
                "2906c908d115d362", "a0a1a2a3a4a5a6a7a8a9aaabacadaeaf", "1f19ed3cef8a211baf306faeeee7aac6",
                "b8279f89621ed327a9c39f6a27247358", 0x6c80
            ),
            (
                "2906c908d115d362", "b0b1b2b3b4b5b6b7b8b9babbbcbdbebf", "aa979a48bd8cdf293a0709b9c1eb1930",
                "f72570c3c089a0fe28758357afffb8d2", 0x0c48
            ),
            (
                "87e1b004e235a130", "235bf7e62823d358dca4ba50b1535f4b", "a6f5306baf6d050af23ba4bd6b9dd960",
                "01f8d1927126f194082572d49b1fdc73", nil
            ),
        ] as [(String, String, String, String, UInt16?)])
    func keysFollowTheVectors(
        fabric: String, epochKey: String, operational: String, privacy: String, session: UInt16?
    ) {
        let key = GroupKey.operationalKey(
            epochKey: hex(epochKey), compressedFabricID: UInt64(bigEndian: hex(fabric)))
        #expect(key == hex(operational))
        #expect(GroupKey.privacyKey(operationalKey: key) == hex(privacy))
        if let session { #expect(GroupKey.sessionID(operationalKey: key) == session) }
    }

    private static let key = GroupKey(
        epochKey: hex("b0b1b2b3b4b5b6b7b8b9babbbcbdbebf"), compressedFabricID: 0x87e1_b004_e235_a130)
    private static let message = Message(
        protocolID: 0x7d20, opcode: 0x64, exchangeID: 0x0eee, isFromInitiator: true, needsAcknowledgement: false,
        acknowledged: nil, payload: [])

    /// `TestSessionManagerDispatch.cpp`: "secure group message (no privacy)" and "private group message".
    private static let vectors: [(hidesHeader: Bool, counter: UInt32, bytes: String)] = [
        (false, 0x1234_5678, "067ddb01785634120100000000000000020065c767bc6cda0106c9801323900e9b3ce6d4bb0327d6"),
        (true, 0x1234_5679, "067ddb81d926afce24c8a0981bdd44f4e7302b2f915a66c9596290ebe4408217b3c0c921a2fca4e1"),
    ]

    @Test(arguments: vectors) func messagesFollowTheVectors(
        hidesHeader: Bool, counter: UInt32, bytes: String
    ) throws {
        // When
        let sealed = try Self.key.seal(Self.message, from: 1, to: 2, counter: counter, hidesHeader: hidesHeader)
        let opened = try #require(Self.key.open(hex(bytes)))

        // Then
        #expect(sealed == hex(bytes))
        #expect(GroupKey.sessionID(of: sealed) == Self.key.sessionID)
        #expect(opened == (2, 1, counter, Self.message))
    }

    @Test(arguments: vectors) func damagedMessagesAreRefused(hidesHeader: Bool, counter: UInt32, bytes: String) {
        let bytes = hex(bytes)
        for count in 0..<bytes.count { #expect(Self.key.open(Array(bytes[..<count])) == nil) }
        for position in bytes.indices {
            var damaged = bytes
            damaged[position] ^= 0x01
            // The session identifier of a message without privacy is authenticated too.
            #expect(Self.key.open(damaged) == nil, "byte \(position)")
        }
    }

    @Test func countersRollOver() {
        var window = ReplayWindow()
        let isNew = [.max - 1, 1, .max, .max, 1, 0, 1 << 31].map { window.accept($0, rollsOver: true) }
        #expect(isNew == [true, true, true, false, false, true, true])
    }
}
