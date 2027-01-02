# Constraints

Last reviewed: 2027-01-01

## Floor

- No new checker suppressions, disabled or skipped tests (`.disabled`, `withKnownIssue` without a linked issue), `fatalError("TODO")`-style stubs, or secrets in source.
- No deleted tests or removed assertions without a reason in the commit message.
- Test vectors stay identical to their published source.
- Do not weaken this file to make a change pass.

## Enforced checks

Run these before handing back a code change; each must pass.

| Dimension | Rule | Checked by |
|-----------|------|------------|
| Diff integrity | 0 whitespace errors | `git diff --check main` |
| Compilation | 0 errors, debug and release; warnings are errors | `swift build --build-tests` and `swift build -c release` |
| Behaviour | 0 failing tests, on macOS and Linux | `swift test` |
| Interoperability | 0 failures in both directions | `Interop/run.sh` when a change touches messages, sessions, certificates, clusters or discovery |
| Formatting | 0 lint findings, with swift-format 6.3 | `swift-format lint --strict --parallel --recursive Sources Tests Package.swift Interop/Sources Interop/Package.swift Architecture/Tests Architecture/Package.swift Benchmarks/Benchmarks Benchmarks/Package.swift Tools/Sources Tools/Tests Tools/Package.swift` |
| Public API | 0 breaking changes against the base branch, unless intended and called out in the pull request | `swift package diagnose-api-breaking-changes main` |
| Workflows and YAML | 0 findings | `actionlint`, `zizmor .github/workflows` and `yamllint --strict .` |
| Architecture rules | 0 findings from the rules in `docs/architecture-rules.md`, and the rules document up to date | `swift test --package-path Architecture` (macOS) |
| Generated code | `Sources/*/Generated` is exactly what the generator writes; never edited by hand | `Tools/generate.sh --check` and `swift test --package-path Tools` |
| Time and memory | 0 budgets of `Benchmarks/Thresholds` exceeded | `swift package benchmark thresholds check` in `Benchmarks/` (macOS) when a change touches messages, sessions or interactions |
| Size | a stripped controller stays under its budget, and so does one with `MatterClusters` | `Benchmarks/size.sh` (macOS) before a release |
| Dependency budget | `Matter` imports only swift-crypto and swift-spake2plus; `MatterClusters` imports only `Matter`; `MatterNIO` adds SwiftNIO and swift-mdns; no Foundation in `Sources/` | the architecture rules, with `Budget.swift` |

## Pure Swift

- Every line of ours is Swift, in this package and in this account's own packages.
- Other dependencies come from Apple or swiftlang only. They are trusted, whatever language they contain: swift-crypto carries BoringSSL, and SwiftNIO some C.
- The operating system's own frameworks, such as CoreBluetooth or CoreNFC, are allowed in products that are only about them, never in `Matter`.
- This leaves out the C++ SDK, and a WebRTC or OpenThread library from anyone else. What needs one is written here in Swift, or left to the app through a protocol.

The architecture rules check the files, the packages and the imports.
