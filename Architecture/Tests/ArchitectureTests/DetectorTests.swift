import LLMCheck
import Testing

/// Each detector on snippets: it finds what its rule forbids, and nothing that its rule allows.
@Suite("Detectors")
struct DetectorTests {
    func scope(_ source: String) -> Scope {
        Scope(files: [SourceFile(path: "Sources/Library/File.swift", source: source)])
    }

    @Test func crashes() {
        let found = Detect.crashes(
            in: scope(
                """
                fatalError("TODO")
                precondition(size >= 0)
                let data = try! encode(log)
                let response = task.response as! HTTPURLResponse
                let url = URL(string: text)!
                // fatalError() and try! are fine in a comment.
                let message = "x! as! y"
                if !isEmpty, size != 1 { reporter.fatalError() }
                """))
        #expect(found.map(\.location.line).sorted() == [1, 2, 3, 4, 5])
    }

    @Test func globalState() {
        let found = Detect.globalState(
            in: scope(
                """
                public final class Manager {
                  public static let shared = Manager()
                  static var count = 0
                  static var observed = 0 { didSet {} }
                  static let limit = 10
                  static var computed: Int { 1 }
                  @TaskLocal static var requestID: String?
                  var instance = 0
                }
                var global = 0
                let constant = 1
                """))
        #expect(found.map(\.name) == ["shared", "count", "observed", "global"])
    }

    @Test func usesOfShared() {
        let found = Detect.usesOfShared(
            in: scope(
                """
                let session = URLSession.shared
                func load(client: Client = .shared) {}
                let sharedValue = state.sharedCount
                """))
        #expect(found.map(\.location.line) == [1, 2])
    }

    @Test func growingEnums() {
        let found = Detect.enumsThatCannotGrow(
            in: scope(
                """
                public enum Closed { case a }
                @nonexhaustive public enum Open { case a }
                public enum Namespace {}
                public struct Field { public enum Value { case a } }
                enum Internal { case a }
                """), closed: ["Field.Value"])
        #expect(found.map(\.name) == ["Closed"])
    }

    @Test func sendability() {
        let found = Detect.typesSilentOnSendability(
            in: scope(
                """
                public struct Silent: Hashable {
                  public enum Nested { case a }
                }
                public struct Stated: Hashable, Sendable {}
                public class Refused: ~Sendable {}
                public enum Failure: Error { case a }
                public enum Namespace {}
                public struct Later {}
                extension Later: Sendable {}
                struct Internal {}
                public protocol Command: Sendable {}
                public protocol Simple: Command {}
                public struct Toggle: Simple {}
                """))
        #expect(Set(found.map(\.qualifiedName)) == ["Silent", "Silent.Nested"])
    }

    @Test func secondWaysToFail() {
        let found = Detect.secondWaysToFail(
            in: scope(
                """
                public func a() -> Result<Int, any Error> { .success(1) }
                public func b(completion: @escaping (Int) -> Void) {}
                public func c() -> AnyPublisher<Int, Never> { publisher }
                public func d() async throws -> Int { 1 }
                func e() -> Result<Int, any Error> { .success(1) }
                """))
        #expect(found.map(\.name) == ["a", "b", "c"])
    }

    @Test func undocumented() {
        let found = Detect.undocumented(
            in: scope(
                """
                public struct Bare: Sendable {}
                /// Documented.
                public struct Documented: Transport {
                  public init() {}
                  /// Documented.
                  public func run() {}
                  public func stop() {}
                  public func send() {}
                }
                /// Documented.
                public protocol Transport: Sendable {
                  func send()
                }
                """))
        #expect(found.map(\.qualifiedName) == ["Bare", "Documented.stop"])
    }

    @Test func imports() {
        let source = """
            import Crypto
            public import NIOCore
            public import Matter
            """
        let allowed: [String: Set<String>] = ["Library": ["Crypto", "Matter"]]
        #expect(Detect.importsOverBudget(in: scope(source), allowed: allowed).map(\.location.line) == [2])
        #expect(Detect.importsOverBudget(in: scope(source), allowed: ["Other": ["Crypto"]]).count == 3)
        #expect(Detect.publicImports(in: scope(source), allowed: ["Matter"]).map(\.location.line) == [2])
    }

    @Test func foreignCode() {
        let found = Detect.foreignPackages(
            in: scope(
                """
                let dependencies: [Package.Dependency] = [
                  .package(url: "https://github.com/apple/swift-nio", from: "2.0.0"),
                  .package(url: "https://github.com/applesauce/webrtc", from: "1.0.0"),
                  .package(url: "https://example.com/apple/swift-nio", from: "1.0.0"),
                  .package(path: ".."),
                ]
                """),
            owners: ["apple"])
        #expect(found.map(\.location.line) == [3, 4])
        #expect(Detect.foreignFiles(["Matter/TLV.swift", "Matter/tlv.c", "Matter/include/tlv.h"]).count == 2)
    }

    @Test func publicSymbols() {
        let found = Detect.publicSymbols(
            in: scope(
                """
                public struct Lamp { public var isOn = false; var level = 0; public init() {} }
                """))
        #expect(found.count == 3)
    }

    @Test func threadAssumptions() {
        let found = Detect.threadAssumptions(
            in: scope(
                """
                DispatchQueue.main.async { finish() }
                if Thread.isMainThread { finish() }
                MainActor.assumeIsolated { finish() }
                dispatchPrecondition(condition: .onQueue(queue))
                let bundle = Bundle.main
                """))
        #expect(found.map(\.location.line).sorted() == [1, 2, 3, 4])
    }

    @Test func pinnedDependencies() {
        let found = Detect.pinnedDependencies(
            in: scope(
                """
                let dependencies: [Package.Dependency] = [
                  .package(url: "https://example.com/a.git", exact: "1.0.0"),
                  .package(url: "https://example.com/b.git", branch: "main"),
                  .package(url: "https://example.com/c.git", from: "1.0.0"),
                  .package(url: "https://example.com/d.git", "509.0.0"..<"605.0.0"),
                ]
                """))
        #expect(found.map(\.location.line) == [2, 3])
    }
}
