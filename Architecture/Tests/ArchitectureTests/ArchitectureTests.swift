import Foundation
import LLMCheck
import Testing

/// The rules, run on the library. A failure prints the rule, why it exists and how to fix it.
@Suite("Architecture rules")
struct ArchitectureTests {
    static func sources() throws -> Scope { try Codebase().productionCode.in("/Sources") }
    static func tests() throws -> Scope { try Codebase().testCode.in("/Tests") }

    /// A wrong path would make every rule pass on nothing.
    @Test func rulesReadSomething() throws {
        #expect(!(try Self.sources().relativePaths.isEmpty))
        #expect(!(try Self.tests().relativePaths.isEmpty))
    }

    @Test func libraryNeverCrashes() throws {
        expectNone(Detect.crashes(in: try Self.sources()), rule: .libraryNeverCrashes)
    }

    @Test func consumerOwnsTheLifetime() throws {
        expectNone(Detect.globalState(in: try Self.sources()), rule: .consumerOwnsTheLifetime)
        expectNone(Detect.usesOfShared(in: try Self.sources()), rule: .consumerOwnsTheLifetime)
    }

    @Test func uncheckedSendableExplainsItself() throws {
        expectNone(try Self.sources().uncommentedUncheckedSendable, rule: .uncheckedSendableExplainsItself)
    }

    @Test func libraryAssumesNoThread() throws {
        expectNone(Detect.threadAssumptions(in: try Self.sources()), rule: .libraryAssumesNoThread)
    }

    @Test func publicTypesStateSendability() throws {
        expectNone(Detect.typesSilentOnSendability(in: try Self.sources()), rule: .publicTypesStateSendability)
    }

    @Test func publicEnumsCanGrow() throws {
        let found = Detect.enumsThatCannotGrow(in: try Self.sources(), closed: Budget.closedEnums)
        expectNone(found, rule: .publicEnumsCanGrow)
    }

    @Test func oneWayToFail() throws {
        expectNone(Detect.secondWaysToFail(in: try Self.sources()), rule: .oneWayToFail)
    }

    @Test func publicAPIIsDocumented() throws {
        expectNone(Detect.undocumented(in: try Self.sources()), rule: .publicAPIIsDocumented)
    }

    @Test func importsStayWithinBudget() throws {
        expectNone(
            Detect.importsOverBudget(in: try Self.sources(), allowed: Budget.imports), rule: .importsStayWithinBudget)
    }

    @Test func dependenciesStayOutOfTheInterface() throws {
        expectNone(
            Detect.publicImports(in: try Self.sources(), allowed: Budget.publicImports),
            rule: .dependenciesStayOutOfTheInterface)
    }

    @Test func libraryIsPureSwift() throws {
        let manifest = try Codebase().productionCode.in("/Package.swift")
        expectNone(Detect.foreignPackages(in: manifest, owners: Budget.owners), rule: .libraryIsPureSwift)
        let sources = URL(filePath: #filePath).appending(path: "../../../../Sources").standardized
        let files = try FileManager.default.subpathsOfDirectory(atPath: sources.path).filter { path in
            try sources.appending(path: path).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
        }
        #expect(files.count > 30)
        #expect(Detect.foreignFiles(files).isEmpty, "\(Rule.libraryIsPureSwift.title)")
    }

    /// Raise the budget with the change that needs it, and say in the pull request what users get for it. Generated code
    /// doesn't count: it is what the protocol has, and `Tools/generate.sh --check` compares it with the generator's output.
    @Test func interfaceStaysWithinBudget() throws {
        let generated = try Self.sources().in("Generated")
        #expect(!generated.relativePaths.isEmpty)
        let count = Detect.publicSymbols(in: try Self.sources().excluding("Generated")).count
        #expect(count > 0 && count <= Budget.publicSymbols)
    }

    @Test func dependenciesAcceptNewVersions() throws {
        let manifest = try Codebase().productionCode.in("/Package.swift")
        #expect(!manifest.relativePaths.isEmpty)
        expectNone(Detect.pinnedDependencies(in: manifest), rule: .dependenciesAcceptNewVersions)
    }

    @Test func testsUseSwiftTesting() throws {
        expectNone(try Self.tests().xcTestImports, rule: .testsUseSwiftTesting)
    }

    @Test func testsAreNotDisabled() throws {
        expectNone(try Self.tests().disabledTests, rule: .testsAreNotDisabled)
        expectNone(try Self.tests().unexplainedKnownIssues, rule: .testsAreNotDisabled)
    }

    /// Keeps `docs/architecture-rules.md` in step with the rules, so that agents can read them before they write code.
    /// Regenerate it with `LLM_CHECK_RECORD=1 swift test --package-path Architecture`.
    @Test func rulesDocumentIsUpToDate() throws {
        let catalog = RuleCatalog(allRules)
        #expect(catalog.duplicateIDs.isEmpty)
        try expectFile(
            "docs/architecture-rules.md", in: Codebase(),
            matches: catalog.markdown(
                title: "Architecture rules",
                introduction: """
                    The mechanical part of `CODING_STANDARDS.md` and `CONSTRAINTS.md`, checked by \
                    `swift test --package-path Architecture` (macOS) with \
                    [swift-llm-check](https://github.com/mackoj/swift-llm-check). Generated from the rules; do not edit by hand.
                    """))
    }
}
