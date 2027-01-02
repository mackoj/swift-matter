import Testing

@testable import ClusterGenerator

@Suite("Cluster generator")
struct ClusterGeneratorTests {
    private static let source = """
        // Made up, to have a bit of everything.
        struct SharedStruct {
          optional char_string<16> label = 0;
        }

        /** A comment
            on two lines. */
        provisional cluster Fan = 64512 {
          revision 2;

          enum AirflowEnum : enum8 {
            kForward = 0;
            kIn = 1;
            kWiFiURL = 2 [spec_name = "Wi-Fi URL"];
          }

          bitmap Feature : bitmap32 {
            kMultiSpeed = 0x1;
          }

          fabric_scoped struct EntryStruct {
            fabric_sensitive node_id node = 1;
            optional nullable int8u weight = 2;
            SharedStruct shared[] = 3;
            fabric_idx fabricIndex = 254;
          }

          critical event access(read: administer) Stalled = 1 {
            AirflowEnum airflow = 0;
          }

          readonly attribute optional nullable int8u speed = 0;
          attribute access(write: manage) EntryStruct entries[] = 1;
          readonly attribute int16u clusterRevision = 65533;

          request struct SpinRequest {
            AirflowEnum airflow = 0;
            int8u time = 1;
          }

          response struct SpinResponse = 5 {
            int8u speed = 0;
          }

          /** What the SDK says. */
          fabric timed command access(invoke: administer) Spin(SpinRequest): SpinResponse = 4;
          command Stop(): DefaultSuccess = 6;
        }
        """

    private func fan(_ notes: ClusterNotes = ClusterNotes(source: "Fan", doc: "A fan.")) throws -> String {
        try #require(try Generator(source: Self.source).files([notes])["MatterClusters/Fan.swift"])
    }

    @Test func theSameInputGivesTheSameOutput() throws {
        #expect(try fan() == fan())
    }

    @Test func attributesSayWhatTheirTypeDoesNot() throws {
        let fan = try fan()
        #expect(fan.contains("    /// Optional.\n    public static let speed = Attribute<UInt8?>(0x0000)\n"))
        #expect(
            fan.contains(
                "    /// Written by who manages the device.\n    public static let entries = Attribute<[Entry]>(0x0001)\n"
            ))
        #expect(!fan.contains("clusterRevision"))
    }

    @Test func aNewEnumerationKeepsUnknownValues() throws {
        let fan = try fan()
        #expect(fan.contains("public struct Airflow: ClusterEnumeration {"))
        #expect(fan.contains("public static let `in` = Self(rawValue: 1)"))
        #expect(fan.contains("public static let wiFiURL = Self(rawValue: 2)"))
    }

    @Test func aFieldMayBeAbsentNullOrHidden() throws {
        let fan = try fan()
        #expect(fan.contains("public var node: NodeID\n"))
        #expect(fan.contains("public var fabricIndex: FabricIndex?\n"))
        #expect(fan.contains("public var weight: UInt8??\n"))
        #expect(fan.contains("weight = if let value = tlv[2] { .some(try UInt8?(tlv: value)) } else { nil }"))
        #expect(fan.contains("1: node.tlv, 2: weight?.tlv, 3: shared.tlv, 254: fabricIndex?.tlv"))
    }

    @Test func aCommandSaysItsResponseAndWhetherItIsTimed() throws {
        let fan = try fan()
        #expect(fan.contains("public typealias Response = Fan.SpinResponse"))
        #expect(fan.contains("public static let responseID: CommandID? = 0x05"))
        #expect(fan.contains("public static let isTimed = true"))
        #expect(fan.contains("public struct SpinResponse: TLVConvertible {"))
        #expect(fan.contains("public struct Stop: FieldlessCommand {"))
    }

    @Test func anEventHasItsPriority() throws {
        #expect(try fan().contains("public static let priority = EventPriority.critical"))
    }

    @Test func theSDKsWordsAreNotCopied() throws {
        #expect(!(try fan().contains("What the SDK says")))
    }

    @Test func notesChangeNamesTypesAndDefaults() throws {
        let notes = ClusterNotes(
            source: "Fan", doc: "A fan.",
            commands: [
                "Spin": .init(
                    "Turns it.",
                    fields: [
                        "airflow": .init(name: "direction", isUnlabeled: true),
                        "time": .init(type: "TenthsOfSecond", initial: ".zero"),
                    ])
            ])
        let fan = try fan(notes)
        #expect(fan.contains("public init(_ direction: Airflow, time: TenthsOfSecond = .zero) {"))
        #expect(fan.contains("1: min(time.rawValue, 255).tlv"))
    }

    @Test func aCommandFollowsTheNameOfItsResponse() throws {
        let types = ["SpinResponse": TypeNote(name: "Turned", fields: ["speed": .init(mayBeMissing: true)])]
        let fan = try fan(ClusterNotes(source: "Fan", doc: "A fan.", types: types))
        #expect(fan.contains("public typealias Response = Fan.Turned\n"))
        #expect(fan.contains("public struct Turned: TLVConvertible {"))
        #expect(fan.contains("public var speed: UInt8?\n"))
    }

    @Test(arguments: [
        ("WiFi", "wiFi"), ("URLPath", "urlPath"), ("XY", "xy"), ("CR2", "cr2"), ("LR932", "lr932"), ("Blue", "blue"),
    ])
    func abbreviationsStartInLowercase(name: String, expected: String) {
        #expect(ClusterWriter.lowerCamel(name) == expected)
    }

    @Test func aClusterOutsideMatterImportsIt() throws {
        #expect(try fan().contains("\npublic import Matter\n"))
        let inside = ClusterNotes(source: "Fan", module: .matter, doc: "A fan.")
        let file = try Generator(source: Self.source).files([inside])["Matter/Fan.swift"]
        #expect(try !#require(file).contains("import"))
    }

    @Test func namesThatClashStayApart() throws {
        let source = """
            cluster Fan = 1 {
              enum Type : enum8 { kTall = 0; }
              enum BladeEnum : enum8 { kShort = 0; }
              struct BladeStruct { BladeEnum length = 0; }
              enum FanEnum : enum8 { kOne = 1; }
              critical event Test = 0 { Type type = 0; }
              readonly attribute BladeStruct blades[] = 0;
              readonly attribute FanEnum fan = 1;
              command Test(): DefaultSuccess = 0;
              command Fan(): DefaultSuccess = 1;
            }
            """
        let files = try Generator(source: source).files([ClusterNotes(source: "Fan", doc: "A fan.")])
        let fan = try #require(files["MatterClusters/Fan.swift"])
        for name in ["Kind", "BladeEnum", "BladeStruct", "FanEnum", "Test", "TestEvent", "Fan"] {
            #expect(fan.contains("public struct \(name):"), "\(name)")
        }
        #expect(fan.contains("public typealias Cluster = MatterClusters.Fan\n"))
    }

    @Test(arguments: [
        ClusterNotes(source: "Fun", doc: ""),
        ClusterNotes(source: "Fan", doc: "", features: ["kMultiSped": "Typo."]),
        ClusterNotes(source: "Fan", doc: "", attributes: ["sped": "Typo."]),
        ClusterNotes(source: "Fan", doc: "", types: ["AirflowEnum": .init(values: ["kFoward": "Typo."])]),
        ClusterNotes(source: "Fan", doc: "", types: ["EntryStruct": .init(fields: ["nod": .init(doc: "Typo.")])]),
        ClusterNotes(source: "Fan", doc: "", fields: ["tim": .init(doc: "Typo.")]),
        ClusterNotes(source: "Fan", doc: "", commands: ["Spin": .init(fields: ["tim": .init(doc: "Typo.")])]),
    ])
    func aNoteAboutNothingStopsTheGenerator(_ notes: ClusterNotes) {
        #expect(throws: GeneratorError.self) { try fan(notes) }
    }

    @Test(arguments: [
        "cluster Fan = 1 {", "cluster Fan = 1 { attribute int8u speed; }", "/* no end", "widget Fan {}",
        "cluster Fan = 1 { event Stalled = 1 {} }",
    ])
    func aBadFileIsRefused(_ source: String) {
        #expect(throws: GeneratorError.self) { try Generator(source: source) }
    }

    @Test func aTypeWithoutASwiftOneStopsTheGenerator() throws {
        let generator = try Generator(source: "cluster Fan = 1 { readonly attribute parsecs distance = 0; }")
        #expect(throws: GeneratorError.self) { try generator.files([ClusterNotes(source: "Fan", doc: "A fan.")]) }
    }
}
