import Foundation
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

    // MARK: Families

    private static let doors = """
        cluster FrontDoor = 1 {
          bitmap Feature : bitmap32 { kBell = 0x1; }
          enum StateEnum : enum8 { kOpen = 0; kClosed = 1; }
          enum Tag : enum8 { kWood = 1; }
          struct PanelStruct { Tag tag = 0; }
          critical event Moved = 0 { StateEnum state = 0; }
          readonly attribute StateEnum state = 0;
          readonly attribute PanelStruct panels[] = 1;
          readonly attribute int8u visitors = 2;
          response struct MoveResponse = 1 { StateEnum state = 0; }
          timed command Move(): MoveResponse = 0;
        }
        cluster GarageDoor = 2 {
          bitmap Feature : bitmap32 { kBell = 0x1; }
          enum StateEnum : enum8 { kOpen = 0; kClosed = 1; kHalf = 64; }
          enum Tag : enum8 { kSteel = 1; }
          struct PanelStruct { Tag tag = 0; }
          critical event Moved = 0 { StateEnum state = 0; }
          readonly attribute enum8 state = 0;
          readonly attribute PanelStruct panels[] = 1;
          response struct MoveResponse = 1 { StateEnum state = 0; }
          timed command Move(): MoveResponse = 0;
          command Lift(): MoveResponse = 2;
        }
        """

    private func doors(_ source: String = Self.doors) throws -> [String: String] {
        let family = FamilyNotes(
            name: "DoorBase", clusters: "DoorCluster", doc: "A door.", own: ["Tag"],
            widest: ["StateEnum": "GarageDoor"],
            shared: ClusterNotes(source: "FrontDoor", doc: "What doors share."),
            members: [
                ClusterNotes(source: "FrontDoor", doc: "A front door."),
                ClusterNotes(source: "GarageDoor", doc: "A garage door."),
            ])
        return try Generator(source: source).files([], families: [family])
    }

    @Test func aFamilyHasAProtocolWithWhatAllItsClustersHave() throws {
        let base = try #require(try doors()["MatterClusters/DoorBase.swift"])
        #expect(base.contains("public protocol DoorCluster: Cluster where Features == DoorBase.Features {"))
        #expect(base.contains("associatedtype Tag: ClusterEnumeration\n"))
        #expect(base.contains("public static var state: Attribute<State> { Attribute(0x0000) }"))
        #expect(base.contains("public static var panels: Attribute<[Panel]> { Attribute(0x0001) }"))
        #expect(!base.contains("visitors"))
        // The widest of them has all the values.
        #expect(base.contains("public static let half = Self(rawValue: 64)"))
    }

    @Test func aFamilyIsGenericOverWhatEachClusterHasItsOwnOf() throws {
        let base = try #require(try doors()["MatterClusters/DoorBase.swift"])
        #expect(base.contains("public struct Panel<Owner: DoorCluster>: TLVConvertible {"))
        #expect(base.contains("public var tag: Owner.Tag\n"))
        #expect(base.contains("public typealias Panel = DoorBase.Panel<Self>"))
        #expect(base.contains("public struct MoveResponse: TLVConvertible {"))
        #expect(base.contains("public struct Move<Owner: DoorCluster>: ClusterCommand {"))
        #expect(base.contains("public static var id: CommandID { 0x00 }"))
        #expect(base.contains("public static var isTimed: Bool { true }"))
    }

    @Test func aClusterOfAFamilyHasTheRest() throws {
        let files = try doors()
        let front = try #require(files["MatterClusters/FrontDoor.swift"])
        #expect(
            front.contains("public enum FrontDoor: DoorCluster {\n    public typealias Features = DoorBase.Features\n"))
        #expect(front.contains("public static let visitors = Attribute<UInt8>(0x0002)"))
        #expect(front.contains("public static let wood = Self(rawValue: 1)"))
        #expect(front.contains("public typealias Move = DoorBase.Move<FrontDoor>"))
        #expect(!front.contains("struct State") && !front.contains("struct Panel"))
        let garage = try #require(files["MatterClusters/GarageDoor.swift"])
        #expect(garage.contains("public struct Lift: ClusterCommand {"))
        #expect(garage.contains("public typealias Response = GarageDoor.MoveResponse"))
        #expect(garage.contains("public static let steel = Self(rawValue: 1)"))
    }

    @Test(arguments: [
        ("kOpen = 0; kClosed = 1; }", "kOpen = 1; kClosed = 0; }"),
        ("struct PanelStruct { Tag tag = 0; }\n  critical", "struct PanelStruct { Tag tag = 3; }\n  critical"),
        ("timed command Move", "command Move"),
    ])
    func whatDiffersInAFamilyStopsTheGenerator(original: String, other: String) throws {
        let range = try #require(Self.doors.firstRange(of: original))
        #expect(throws: GeneratorError.self) { try doors(Self.doors.replacingCharacters(in: range, with: other)) }
    }

    // MARK: Additions

    @Test func whatTheSDKLeavesOutSaysSo() throws {
        let notes = ClusterNotes(source: "TemperatureAlarm", doc: "An alarm.")
        let file = try Generator(source: Self.source).files([notes])["MatterClusters/TemperatureAlarm.swift"]
        #expect(try #require(file).hasPrefix("// Generated by Tools/generate.sh from our own description"))
        #expect(!(try fan().contains("our own description")))
    }

    @Test(arguments: ["TemperatureAlarm = 7", "Other = 0x64"])
    func anAdditionThatTheSDKHasStopsTheGenerator(cluster: String) {
        #expect(throws: GeneratorError.self) { try Generator(source: "cluster \(cluster) {}") }
    }

    // MARK: Mistakes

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

    /// The SDK refuses a number that is too wide for its field.
    @Test(arguments: [("int32u", true), ("int8u", false), ("int32s", false)])
    func aUnitHasTheWidthOfItsField(_ type: String, isRight: Bool) throws {
        let generator = try Generator(source: "cluster Fan = 1 { readonly attribute \(type) age = 0; }")
        let notes = ClusterNotes(source: "Fan", doc: "A fan.", attributes: ["age": .init(type: "ElapsedSeconds")])
        if isRight {
            #expect(try generator.files([notes]).values.contains { $0.contains("Attribute<ElapsedSeconds>") })
        } else {
            #expect(throws: GeneratorError.self) { try generator.files([notes]) }
        }
    }

    @Test(
        arguments: [
            ("measuredValue", "Measured Value"), ("primary1X", "Primary 1 X"), ("NOCs", "NOCs"),
            ("wiFiBand", "Wi-Fi Band"),
            ("PINCode", "PIN Code"), ("rssi", "RSSI"),
            ("currentPositionLiftPercent100ths", "Current Position Lift Percent 100ths"),
        ])
    func aNameIsMadeOfWords(name: String, title: String) {
        #expect(NamesWriter.title(name) == title)
    }

    private static let devices = """
        <deviceType>
            <typeName>A Fan</typeName>
            <deviceId editable="false">0x002B</deviceId>
            <revision editable="false">3</revision>
            <clusters lockOthers="true">
                <include cluster="On/Off" client="false" server="true"></include>
            </clusters>
        </deviceType>
        <deviceType>
            <typeName>Made for a test</typeName>
            <deviceId editable="false">0xFFF10003</deviceId>
        </deviceType>
        """

    @Test func aDeviceTypeHasANameAndARevision() throws {
        let types = try DeviceTypeDescription.all(in: Self.devices)
        #expect(types == [.init(name: "A Fan", id: 0x2b, revision: 3, clusters: ["On/Off"])])
    }

    @Test func whatADeviceTypeRequiresIsWritten() throws {
        // Given: a fan that must have a speed and take a command, and may have a light
        let devices = """
            <deviceType>
              <typeName>Tall Fan</typeName>
              <deviceId editable="false">0x002B</deviceId>
              <deviceRevision editable="false">4</deviceRevision>
              <clusters lockOthers="true">
                <include cluster="Fan" client="false" server="true" clientLocked="true" serverLocked="true">
                  <requireCommand>Spin</requireCommand>
                  <requireCommand>SpinResponse</requireCommand>
                </include>
                <include cluster="Light" client="false" server="false" clientLocked="true" serverLocked="false"></include>
              </clusters>
            </deviceType>
            """
        let source = """
            cluster Fan = 1 {
              readonly attribute int8u speed = 0;
              readonly attribute optional int8u noise = 1;
              readonly attribute int16u clusterRevision = 65533;
              command Spin(): DefaultSuccess = 2;
              command Stop(): DefaultSuccess = 3;
            }
            cluster Light = 2 {
              readonly attribute optional int8u color = 0;
            }
            """

        // When
        var writer = NamesWriter(
            clusters: try Parser.parse(source).clusters,
            deviceTypes: try DeviceTypeDescription.all(in: devices))
        let file = try writer.requirements()

        // Then
        #expect(file.contains("case 0x002b: [0x0001]\n"))
        #expect(file.contains("case (0x002b, 0x0001): [0x02]\n"))
        #expect(file.contains("(0x0000, \"Speed\")\n"))
        for absent in ["Noise", "Stop", "Color", "0xfffd"] { #expect(!file.contains(absent), "\(absent)") }
    }

    @Test func aFileWithoutDeviceTypesIsRefused() {
        #expect(throws: GeneratorError.self) { try DeviceTypeDescription.all(in: "<configurator/>") }
    }

    @Test func aClusterIsNamedAsTheDeviceTypesNameIt() throws {
        var writer = NamesWriter(
            clusters: try Parser.parse("cluster OnOff = 6 {\n revision 6;\n}").clusters,
            deviceTypes: try DeviceTypeDescription.all(in: Self.devices))
        let file = writer.file()
        #expect(file.contains("case 0x0006: \"On/Off\""))
        #expect(file.contains("case 0x0006: 6"))
        #expect(file.contains("case 0x002b: \"A Fan\""))
    }
}
