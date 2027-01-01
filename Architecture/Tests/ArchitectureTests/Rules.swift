import LLMCheck

extension RuleCategory {
    static let safety = RuleCategory(
        "safety", description: "Crashes, global state and concurrency. Read before you add a type or handle a failure.")
    static let interface = RuleCategory(
        "interface", description: "The public API. Read before you make anything public.")
    static let dependencies = RuleCategory(
        "dependencies", description: "What the library imports. Read before you add an `import` to `Sources`.")
    static let testing = RuleCategory(
        "testing", description: "Swift Testing, and no silenced tests. Read before you add or skip a test.")
}

/// Every rule, in the order of `docs/architecture-rules.md`.
let allRules: [Rule] = [
    .libraryNeverCrashes, .consumerOwnsTheLifetime, .uncheckedSendableExplainsItself, .libraryAssumesNoThread,
    .publicTypesStateSendability, .publicEnumsCanGrow, .oneWayToFail, .publicAPIIsDocumented,
    .dependenciesStayOutOfTheInterface,
    .libraryIsPureSwift, .importsStayWithinBudget,
    .dependenciesAcceptNewVersions, .testsUseSwiftTesting, .testsAreNotDisabled,
]

extension Rule {
    static let libraryNeverCrashes = Rule(
        id: "library-never-crashes",
        title: "Library code has no `fatalError`, `precondition`, `try!`, `as!` or force unwrap.",
        category: .safety,
        rationale:
            "A crash in a library is a crash of the app, and the app's users pay for it. Only the caller can decide what a failure means.",
        howToFix:
            "Check the input at the start of the function and throw a typed error, or accept a type that was validated already.",
        badExample: "return tracks.first!",
        goodExample: "guard let first = tracks.first else { throw .emptyPlaylist }\nreturn first"
    )

    static let consumerOwnsTheLifetime = Rule(
        id: "consumer-owns-the-lifetime",
        title: "The library has no `shared` instance and no global mutable state.",
        category: .safety,
        rationale:
            "A singleton exists before it is configured, can't be released and can't be replaced in a test. Two accounts or two tests then share one state.",
        howToFix: "Publish a client that the app creates, keeps and drops. Constant values may be `static let`.",
        badExample: "public static let shared = ForecastManager()",
        goodExample:
            "public static func live(configuration: Configuration) throws(ConfigurationError) -> ForecastClient"
    )

    static let uncheckedSendableExplainsItself = Rule(
        id: "unchecked-sendable-explains-itself",
        title: "Each `@unchecked Sendable` has a comment that says why it is safe.",
        category: .safety,
        rationale:
            "It turns off the data-race check for the type. The next reader needs the reason in order to keep it true.",
        howToFix:
            "Use a `Mutex` or an actor and drop `@unchecked`. If you can't, write the invariant in a `//` comment just above.",
        badExample: "final class Cache: @unchecked Sendable {}",
        goodExample:
            "// Safe: `storage` is only touched while `lock` is held.\nfinal class Cache: @unchecked Sendable {}"
    )

    static let libraryAssumesNoThread = Rule(
        id: "library-assumes-no-thread",
        title: "The library never checks, assumes or picks the main thread.",
        category: .safety,
        rationale:
            "Careful apps call third-party code from an actor of their own. An assumption about the thread crashes there, and a hop to the main thread slows the app down.",
        howToFix:
            "Use `async` functions, which resume where the caller was. If the library is about UI, mark its types `@MainActor` and let the compiler check it.",
        badExample: "DispatchQueue.main.async { completion(image) }",
        goodExample: "return image"
    )

    static let publicTypesStateSendability = Rule(
        id: "public-types-state-sendability",
        title: "Each public struct, class and enum says whether it is `Sendable`.",
        category: .interface,
        rationale:
            "The compiler doesn't infer `Sendable` for public types. A missing one blocks every user with Swift 6 mode, and they can't add it themselves.",
        howToFix:
            "Add `Sendable`. If the type must not cross isolation, write `~Sendable` (Swift 6.4), or leave it out on purpose with a baseline entry.",
        badExample: "public struct Forecast: Hashable {}",
        goodExample: "public struct Forecast: Hashable, Sendable {}"
    )

    static let publicEnumsCanGrow = Rule(
        id: "public-enums-can-grow",
        title: "A public enum is `@nonexhaustive`, unless the protocol closes its list.",
        category: .safety,
        rationale:
            "Without it, a new case breaks every app that switches over the enum, and a new kind of error has to wait for a major version.",
        howToFix:
            "Add `@nonexhaustive`. When the values are those of a field of the protocol, add the enum to `Budget.closedEnums` instead.",
        badExample: "public enum PairingError: Error { case wrongCode }",
        goodExample: "@nonexhaustive\npublic enum PairingError: Error { case wrongCode }"
    )

    static let oneWayToFail = Rule(
        id: "one-way-to-fail",
        title:
            "Public functions are `async` and throw. They return no `Result` or publisher, and take no completion handler.",
        category: .interface,
        rationale:
            "A second style for the same job costs each user a decision, and has to be tested and documented twice.",
        howToFix: "Make the function `async throws` with a typed error, and delete the other version.",
        badExample: "public func load(completion: @escaping (Result<User, any Error>) -> Void)",
        goodExample: "public func user(_ id: User.ID) async throws(UserError) -> User"
    )

    static let publicAPIIsDocumented = Rule(
        id: "public-api-is-documented",
        title: "Each public type and function has a documentation comment.",
        category: .interface,
        rationale:
            "Autocomplete and Swift Package Index show it, and it is often all a user reads. An API that is hard to describe in one line is often the wrong API.",
        howToFix:
            "Write one line that stands alone, then what the signature can't say: errors, units, cancellation, complexity.",
        badExample: "public func finish() -> Body",
        goodExample: "/// Closes the form and returns its body.\npublic consuming func finish() -> Body"
    )

    static let dependenciesStayOutOfTheInterface = Rule(
        id: "dependencies-stay-out-of-the-interface",
        title: "No type of a dependency is in a public signature: only `Matter` is imported with `public import`.",
        category: .interface,
        rationale: "A public import makes each breaking change of that package one of this library too.",
        howToFix: "Use a plain `import`, and give the value a type of this library.",
        badExample: "public import SPAKE2Plus",
        goodExample: "import SPAKE2Plus"
    )

    static let libraryIsPureSwift = Rule(
        id: "library-is-pure-swift",
        title: "Every file of `Sources` is Swift, and packages come from Apple, swiftlang or this account only.",
        category: .dependencies,
        rationale:
            "It is what the README promises. Packages of Apple and swiftlang are trusted, whatever language they contain; code of anyone else is not taken in.",
        howToFix:
            "Write it in Swift. If it is a protocol of its own, give it a package of its own in this account. A framework of the system, such as CoreBluetooth, goes in a product that is only about it, never in `Matter`.",
        badExample: ".package(url: \"https://github.com/stasel/WebRTC\", from: \"150.0.0\")",
        goodExample: ".package(url: \"https://github.com/apple/swift-nio\", from: \"2.106.0\")"
    )

    static let importsStayWithinBudget = Rule(
        id: "imports-stay-within-budget",
        title: "Each target imports only what `Budget.swift` allows it, and never Foundation.",
        category: .dependencies,
        rationale:
            "Each import becomes the user's problem: version conflicts, build time and platforms that stop working. `Matter` does no I/O, and its imports show it.",
        howToFix:
            "Write the small part you need. A new dependency is the maintainer's decision, made in `Budget.swift` and `CONSTRAINTS.md`.",
        badExample: "import Foundation",
        goodExample: "import Crypto"
    )

    static let dependenciesAcceptNewVersions = Rule(
        id: "dependencies-accept-new-versions",
        title: "`Package.swift` pins no dependency to an exact version, a branch or a revision.",
        category: .dependencies,
        rationale:
            "An app has one version of each package. A pin stops every user from taking a fix, and only this library can lift it.",
        howToFix: "Use `from:` with the oldest version that works, or a range for a package with many major versions.",
        badExample: ".package(url: \"https://github.com/apple/swift-http-types.git\", exact: \"1.5.1\")",
        goodExample: ".package(url: \"https://github.com/apple/swift-http-types.git\", from: \"1.5.1\")"
    )

    static let testsUseSwiftTesting = Rule(
        id: "tests-use-swift-testing",
        title: "Tests use Swift Testing, not XCTest.",
        category: .testing,
        rationale: "One framework means one way to write and run a test.",
        howToFix: "Use `@Suite`, `@Test`, `#expect` and `#require`.",
        badExample: "import XCTest",
        goodExample: "import Testing"
    )

    static let testsAreNotDisabled = Rule(
        id: "tests-are-not-disabled",
        title: "No test is disabled, and each known issue says what it is.",
        category: .testing,
        rationale: "A test that doesn't run looks exactly like a test that passes.",
        howToFix:
            "Fix the test or delete it. For a bug that waits for a fix, use `withKnownIssue` with the reason first.",
        badExample: "@Test(.disabled()) func upload() {}",
        goodExample: "withKnownIssue(\"Server drops the last part, see issue 12\") { … }"
    )
}
