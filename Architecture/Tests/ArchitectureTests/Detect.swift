import LLMCheck
import SwiftSyntax

/// The detectors, separate from the rules so that `DetectorTests` can run them on snippets.
enum Detect {
    static let crashingFunctions: Set<String> = ["fatalError", "precondition", "preconditionFailure"]

    static func crashes(in scope: Scope) -> [Match<Syntax>] {
        let calls = scope.calls(named: crashingFunctions).filter { $0.node.receiver == nil }
        return calls.map(\.erased) + scope.forcedTries.map(\.erased) + scope.forcedCasts
            + scope.forceUnwraps.map(\.erased)
    }

    /// A global or static variable that is called `shared` or can change. `@TaskLocal` needs a `static var` and passes.
    static func globalState(in scope: Scope) -> [Declaration] {
        scope.variables.filter { variable in
            let isGlobal = variable.parent == nil || variable.hasModifier("static") || variable.hasModifier("class")
            guard isGlobal, !variable.hasAttribute("TaskLocal") else { return false }
            return variable.name == "shared" || isStoredVar(variable)
        }
    }

    /// A use of someone else's singleton: `URLSession.shared`, `client: Client = .shared`.
    static func usesOfShared(in scope: Scope) -> [Match<MemberAccessExprSyntax>] {
        scope.containing(".shared").nodes(of: MemberAccessExprSyntax.self) {
            $0.node.declName.baseName.text == "shared"
        }
    }

    /// `DispatchQueue.main`, `Thread.isMainThread`, `assumeIsolated`, `dispatchPrecondition`.
    static func threadAssumptions(in scope: Scope) -> [Match<Syntax>] {
        let members = scope.nodes(of: MemberAccessExprSyntax.self) { match in
            let name = match.node.declName.baseName.text
            return name == "isMainThread" || (name == "main" && match.node.base?.trimmedDescription == "DispatchQueue")
        }
        return members.map(\.erased) + scope.calls(named: "assumeIsolated", "dispatchPrecondition").map(\.erased)
    }

    /// `.package(…)` with `exact:`, `branch:` or `revision:`.
    static func pinnedDependencies(in scope: Scope) -> [Match<FunctionCallExprSyntax>] {
        scope.calls(named: "package").filter { call in
            ["exact", "branch", "revision"].contains { call.node.argument(labeled: $0) != nil }
        }
    }

    /// Public types that say nothing about `Sendable`, in the type or in an extension of it. An enum without cases is a
    /// namespace, and an `Error` is always `Sendable`, like what conforms to a `Sendable` protocol of the library.
    static func typesSilentOnSendability(in scope: Scope) -> [Declaration] {
        let extended = Set(scope.extensions.filter { $0.inherits(from: "Sendable") }.map(\.name))
        var known: Set<String> = ["Sendable", "~Sendable", "Error", "Swift.Error", "CodingKey"]
        let protocols = scope.protocols
        while let next = protocols.first(where: { candidate in
            !known.contains(candidate.name) && known.contains { candidate.inherits(from: $0) }
        }) {
            known.insert(next.name)
        }
        return (scope.structs + scope.classes + scope.enums).filter { type in
            guard type.isPublic, !(type.kind == .enum && type.cases.isEmpty) else { return false }
            let states = known.contains { type.inherits(from: $0) }
            return !states && !extended.contains(type.qualifiedName)
        }
    }

    /// Public enums with cases that don't say `@nonexhaustive`, apart from those whose list is closed.
    static func enumsThatCannotGrow(in scope: Scope, closed: Set<String>) -> [Declaration] {
        scope.enums.filter { type in
            guard type.isPublic, !type.cases.isEmpty, !closed.contains(type.qualifiedName) else { return false }
            let attributes = type.syntax.as(EnumDeclSyntax.self)?.attributes.trimmedDescription ?? ""
            return !attributes.contains("@nonexhaustive")
        }
    }

    /// Public functions that return a `Result` or a publisher, or take a completion handler.
    static func secondWaysToFail(in scope: Scope) -> [Declaration] {
        let handlerNames: Set<String> = ["completion", "completionHandler", "callback"]
        return scope.functions.filter { function in
            guard function.isPublic, let signature = function.syntax.as(FunctionDeclSyntax.self)?.signature else {
                return false
            }
            let result = signature.returnClause?.type.trimmedDescription ?? ""
            let returnsWrapper = ["Result<", "Swift.Result<", "AnyPublisher<"].contains { result.hasPrefix($0) }
            let takesHandler = signature.parameterClause.parameters.contains { parameter in
                handlerNames.contains(parameter.firstName.text)
                    || handlerNames.contains(parameter.secondName?.text ?? "")
            }
            return returnsWrapper || takesHandler
        }
    }

    /// Public types and functions without `///`. What a protocol of the library asks for is documented there, and an
    /// initializer that only takes the properties has nothing to add to them.
    static func undocumented(in scope: Scope) -> [Declaration] {
        let kinds: Set<Declaration.Kind> = [.struct, .class, .enum, .actor, .protocol, .function]
        let witnesses = Set(scope.protocols.flatMap(\.functions).map(\.name)).union(["hash", "==", "<"])
        return scope.declarations.filter { declaration in
            guard declaration.isPublic, kinds.contains(declaration.kind), !witnesses.contains(declaration.name) else {
                return false
            }
            return !declaration.syntax.leadingTrivia.contains { piece in
                switch piece {
                case .docLineComment, .docBlockComment: true
                default: false
                }
            }
        }
    }

    /// Imports a target has no right to. The target is the directory under `Sources`.
    static func importsOverBudget(in scope: Scope, allowed: [String: Set<String>]) -> [Match<ImportDeclSyntax>] {
        scope.files.flatMap { file in
            let parts = file.pathComponents
            let target = parts.firstIndex(of: "Sources").flatMap { parts.dropFirst($0 + 1).first } ?? ""
            return Scope(files: [file]).imports.filter { allowed[target]?.contains($0.node.moduleName) != true }
        }
    }

    /// `public import` of a module whose types may not be in the public interface.
    static func publicImports(in scope: Scope, allowed: Set<String>) -> [Match<ImportDeclSyntax>] {
        scope.imports.filter { match in
            match.node.modifiers.contains { $0.name.text == "public" } && !allowed.contains(match.node.moduleName)
        }
    }

    /// `.package(url:)` of an account that isn't allowed.
    static func foreignPackages(in scope: Scope, owners: Set<String>) -> [Match<FunctionCallExprSyntax>] {
        scope.calls(named: "package").filter { call in
            guard let url = call.node.argument(labeled: "url")?.trimmedDescription else { return false }
            return !owners.contains { url.contains("\"https://github.com/\($0)/") }
        }
    }

    /// Files that aren't Swift, among those of a directory.
    static func foreignFiles(_ paths: [String]) -> [String] {
        paths.filter { !$0.hasSuffix(".swift") && !$0.hasSuffix("/.DS_Store") }
    }

    /// Everything that a user can name.
    static func publicSymbols(in scope: Scope) -> [Declaration] { scope.declarations.filter(\.isPublic) }

    private static func isStoredVar(_ variable: Declaration) -> Bool {
        guard let binding = variable.syntax.as(PatternBindingSyntax.self),
            let declaration = binding.parent?.parent?.as(VariableDeclSyntax.self),
            declaration.bindingSpecifier.tokenKind == .keyword(.var)
        else { return false }
        guard let block = binding.accessorBlock else { return true }
        guard case .accessors(let accessors) = block.accessors else { return false }
        return accessors.allSatisfy { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
    }
}
