import Dispatch
import MatterTesting
import Testing

@testable import Matter

/// What an app's screen does: an ordinary class, on the main actor, that isn't `Sendable` by itself.
@MainActor private final class LampModel {
    let light: MatterNode
    var isOn = false

    init(light: MatterNode) { self.light = light }

    func toggle() async throws {
        try await light.invoke(OnOff.Toggle(), endpoint: 1)
        isOn = try await light.read(OnOff.onOff, endpoint: 1)
    }
}

/// A command that tells whether it was encoded on the main queue.
private struct Probe: ClusterCommand {
    typealias Response = NoFields
    static let cluster = OnOff.id
    static let id = OnOff.On.id
    let encodings: AsyncStream<Bool>.Continuation

    init(_ encodings: AsyncStream<Bool>.Continuation) { self.encodings = encodings }
    init(tlv: TLVValue) { encodings = AsyncStream.makeStream(of: Bool.self).continuation }
    var tlv: TLVValue {
        encodings.yield(DispatchQueue.getSpecific(key: mainQueue) == true)
        return .structure([])
    }
}

private let mainQueue = DispatchSpecificKey<Bool>()

@Suite(.timeLimit(.minutes(1))) struct IsolationTests {
    @Test @MainActor func aMainActorModelSeesTheResultOnTheNextLine() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let model = LampModel(light: try await home.controller().commission(code: try code(), attestation: policy))

        // When
        try await model.toggle()

        // Then
        #expect(model.isOn)
    }

    @Test @MainActor func aNodeWorksWhereItIsCalled() async throws {
        // Given
        let home = Home()
        _ = try await home.device()
        let light = try await home.controller().commission(code: try code(), attestation: policy)
        DispatchQueue.main.setSpecific(key: mainQueue, value: true)
        let (encodings, continuation) = AsyncStream.makeStream(of: Bool.self)

        // When
        try await light.invoke(Probe(continuation), endpoint: 1)

        // Then
        var onMain = encodings.makeAsyncIterator()
        #expect(await onMain.next() == true)
    }
}
