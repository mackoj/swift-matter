import Matter
import MatterClusters
import Testing

/// What chip-tool sends for a command or an attribute, and how the library reads it and writes it back.
struct Vector: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let bytes: [UInt8]
    let rewritten: @Sendable (TLVValue) throws -> TLVValue

    init<Owner, Value>(_ attribute: Attribute<Owner, Value>, _ text: String) {
        testDescription = "\(Owner.self) \(attribute.id)"
        bytes = hex(text)
        rewritten = { try Value(tlv: $0).tlv }
    }

    init<Command: ClusterCommand>(_ command: Command.Type, _ text: String) {
        testDescription = "\(Command.Cluster.self) \(command)"
        bytes = hex(text)
        rewritten = { try Command(tlv: $0).tlv }
    }

    func bytesRewritten() throws -> [UInt8] {
        try rewritten(TLVValue(decoding: bytes)).encoded()
    }
}

/// The clusters of media, cameras, network gear and certificates.
@Suite("Media clusters")
struct MediaClusterTests {
    /// A field that the library doesn't know, or reads as another type, is lost on the way.
    @Test(arguments: Vector.all)
    func theLibraryWritesWhatChipToolWrites(vector: Vector) throws {
        #expect(try vector.bytesRewritten() == vector.bytes)
    }

    /// The script gives a different value to each field: a count, in the order of the description.
    @Test func aVectorHasTheValuesOfItsFields() throws {
        let vector = try #require(Vector.channel.first { $0.testDescription.hasSuffix("RecordProgram") })
        let command = try Channel.RecordProgram(tlv: TLVValue(decoding: vector.bytes))
        #expect(command.programIdentifier == "text1" && command.shouldRecordSeries)
        #expect(command.externalIDs.map(\.name) == ["text4", "text7"])
        #expect(command.externalIDs.map(\.value) == ["text5", "text8"])
    }

    @Test func aTelevisionPlaysAnAddress() async throws {
        // Given
        let television = ClusterServer(ContentLauncher.self, revision: 2, features: [.urlPlayback]) { cluster in
            cluster.add(ContentLauncher.acceptHeader, ["video/mp4"])
            cluster.add(ContentLauncher.supportedStreamingProtocols, [.hls])
            cluster.on(ContentLauncher.LaunchURL.self) { command, _ in
                let isSafe = command.contentURL.hasPrefix("https://")
                return .init(
                    status: isSafe ? .success : .urlNotAvailable, data: command.brandingInformation?.providerName)
            }
        }
        let home = Home()
        _ = try await home.device(
            endpoints: [.init(id: 1, deviceTypes: [.init(id: 0x0023, revision: 2)], clusters: [television])])
        let node = try await home.controller().commission(code: code(), attestation: policy)

        // When
        let answer = try await node.invoke(
            ContentLauncher.LaunchURL(
                contentURL: "https://example.com/film.m3u8", brandingInformation: .init(providerName: "Example")),
            endpoint: 1)

        // Then
        #expect(answer.status == .success && answer.data == "Example")
        #expect(try await node.read(ContentLauncher.supportedStreamingProtocols, endpoint: 1) == .hls)
    }

    @Test func whatSeveralClustersHaveIsOneType() {
        let usage = CameraAvStreamManagement.StreamUsage.liveView
        #expect(WebRTCTransportProvider.SolicitOffer(streamUsage: usage, originatingEndpointID: 1).streamUsage == usage)
        let app = ApplicationBasic.Application(catalogVendorID: 0, applicationID: "Example")
        #expect(ApplicationLauncher.LaunchApp(application: app).application == app)
    }
}
