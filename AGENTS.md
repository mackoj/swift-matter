# Agent notes

`swift-matter` is a Swift library, not an app: the Matter smart-home protocol, as a controller and as a device. Usage is in `README.md`.

Read `CONSTRAINTS.md` before writing code. Do not weaken it to make a change pass.

## Project conventions
- Consult `GLOSSARY.md` for domain terms and `CODING_STANDARDS.md` for review rules.
- Before the first edit of any task, create a sibling worktree on its own branch: `git worktree add -b <topic> ../swift-matter-<topic> main`, and make every change there. The main checkout stays clean on `main`.
- The Matter core and application cluster specifications are the source of truth; cite the section a change follows. Where the text is ambiguous, follow the SDK (connectedhomeip), which every shipping device runs, and say so in a comment.

## How to work
- **Plan first.** For a change spanning several files or with more than one reasonable reading, state your assumptions and a short plan (`step → verify: check`), then wait for approval. Name what is unclear instead of guessing.
- **Test first.** A bug gets a failing test that reproduces it; a feature gets a test that exercises it; a refactor keeps every existing test green before and after.
- **Smallest diff.** Every changed line traces to the request. Remove what your change orphans; mention, rather than delete, pre-existing dead code.

## Docs travel with code
`README.md` is the user documentation and DocC comments are the API reference. Update both in the same change as any API or behaviour change. `Tests/MatterNIOTests/ReadmeTests.swift` mirrors the README snippets, so a changed snippet changes its test.

## Build and test
- `swift build` and `swift test`; one test with `swift test --filter <Suite>/<test>`. Pipe through `xcsift` for compact errors.
- CI tests Linux on each push and pull request. Its macOS job is started by hand: run `swift test` on a Mac before pushing.
- Format before handing back Swift changes, with the Swift 6.3 toolchain's swift-format, whose line wrapping the format check expects: `swiftly run swift-format format --in-place --parallel --recursive Sources Tests Package.swift Interop/Sources Interop/Package.swift Architecture/Tests Architecture/Package.swift Benchmarks/Benchmarks Benchmarks/Package.swift Tools/Sources Tools/Tests Tools/Package.swift +6.3`.
- Architecture rules: `swift test --package-path Architecture` (macOS) checks the mechanical part of `CODING_STANDARDS.md` and `CONSTRAINTS.md`, listed in `docs/architecture-rules.md`. Read that list before adding a public type or an import. A failure says why the rule exists and how to fix it: fix the code, never add to a baseline. A new or changed rule needs a `DetectorTests` case, and `LLM_CHECK_RECORD=1 swift test --package-path Architecture` to regenerate the document.
- Generated clusters: `Tools/generate.sh` writes `Sources/*/Generated` from the SDK's `controller-clusters.matter` and `matter-devices.xml`, pinned by commit and checksum. Never edit its output: names, units, defaults and documentation are in the notes of `Tools/Sources/ClusterGenerator`, in our own words. A cluster that this file leaves out is described in its `Additions.swift`, and one that shares a base with others is in its `FamilyMembers.swift`. Never read the SDK's `data_model/` XML for it: its licence forbids derived works.
- Budgets: `swift package benchmark thresholds check` in `Benchmarks/` checks the allocations and the time of commissioning and reads, and `Benchmarks/size.sh` the size. Allocations are a little above what was measured, and times ten times above, since they depend on the machine. To exceed one, raise it in the same change and say in the pull request what users get for it.
- `Interop/run.sh` runs the library against the Matter SDK in Linux containers, in both directions. Passing against ourselves proves little: the SDK reads attributes back in another order, for one.
- `Interop/run.sh vectors` writes `Tests/MatterTests/ClusterVectors.swift` again, from what `chip-tool` sends. Run it when one of its clusters changes its name or its description, and don't edit the file.
- `Interop/run.sh certification [<TC_…>…]` runs the SDK's certification tests against the device: all of them take half an hour. Run it when a change touches the device.

## Agent skills
Issues live in GitHub Issues (`docs/agents/issue-tracker.md`), with the default triage labels (`docs/agents/triage-labels.md`). Domain docs: `docs/agents/domain.md`.
