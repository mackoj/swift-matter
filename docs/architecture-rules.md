# Architecture rules

The mechanical part of `CODING_STANDARDS.md` and `CONSTRAINTS.md`, checked by `swift test --package-path Architecture` (macOS) with [swift-llm-check](https://github.com/mackoj/swift-llm-check). Generated from the rules; do not edit by hand.

## safety

Crashes, global state and concurrency. Read before you add a type or handle a failure.

### Library code has no `fatalError`, `precondition`, `try!`, `as!` or force unwrap.

`library-never-crashes`: A crash in a library is a crash of the app, and the app's users pay for it. Only the caller can decide what a failure means.

**How to fix:** Check the input at the start of the function and throw a typed error, or accept a type that was validated already.

Bad:

```swift
return tracks.first!
```

Good:

```swift
guard let first = tracks.first else { throw .emptyPlaylist }
return first
```

### The library has no `shared` instance and no global mutable state.

`consumer-owns-the-lifetime`: A singleton exists before it is configured, can't be released and can't be replaced in a test. Two accounts or two tests then share one state.

**How to fix:** Publish a client that the app creates, keeps and drops. Constant values may be `static let`.

Bad:

```swift
public static let shared = ForecastManager()
```

Good:

```swift
public static func live(configuration: Configuration) throws(ConfigurationError) -> ForecastClient
```

### Each `@unchecked Sendable` has a comment that says why it is safe.

`unchecked-sendable-explains-itself`: It turns off the data-race check for the type. The next reader needs the reason in order to keep it true.

**How to fix:** Use a `Mutex` or an actor and drop `@unchecked`. If you can't, write the invariant in a `//` comment just above.

Bad:

```swift
final class Cache: @unchecked Sendable {}
```

Good:

```swift
// Safe: `storage` is only touched while `lock` is held.
final class Cache: @unchecked Sendable {}
```

### The library never checks, assumes or picks the main thread.

`library-assumes-no-thread`: Careful apps call third-party code from an actor of their own. An assumption about the thread crashes there, and a hop to the main thread slows the app down.

**How to fix:** Use `async` functions, which resume where the caller was. If the library is about UI, mark its types `@MainActor` and let the compiler check it.

Bad:

```swift
DispatchQueue.main.async { completion(image) }
```

Good:

```swift
return image
```

### A public enum is `@nonexhaustive`, unless the protocol closes its list.

`public-enums-can-grow`: Without it, a new case breaks every app that switches over the enum, and a new kind of error has to wait for a major version.

**How to fix:** Add `@nonexhaustive`. When the values are those of a field of the protocol, add the enum to `Budget.closedEnums` instead.

Bad:

```swift
public enum PairingError: Error { case wrongCode }
```

Good:

```swift
@nonexhaustive
public enum PairingError: Error { case wrongCode }
```

## interface

The public API. Read before you make anything public.

### Each public struct, class and enum says whether it is `Sendable`.

`public-types-state-sendability`: The compiler doesn't infer `Sendable` for public types. A missing one blocks every user with Swift 6 mode, and they can't add it themselves.

**How to fix:** Add `Sendable`. If the type must not cross isolation, write `~Sendable` (Swift 6.4), or leave it out on purpose with a baseline entry.

Bad:

```swift
public struct Forecast: Hashable {}
```

Good:

```swift
public struct Forecast: Hashable, Sendable {}
```

### Public functions are `async` and throw. They return no `Result` or publisher, and take no completion handler.

`one-way-to-fail`: A second style for the same job costs each user a decision, and has to be tested and documented twice.

**How to fix:** Make the function `async throws` with a typed error, and delete the other version.

Bad:

```swift
public func load(completion: @escaping (Result<User, any Error>) -> Void)
```

Good:

```swift
public func user(_ id: User.ID) async throws(UserError) -> User
```

### Each public type and function has a documentation comment.

`public-api-is-documented`: Autocomplete and Swift Package Index show it, and it is often all a user reads. An API that is hard to describe in one line is often the wrong API.

**How to fix:** Write one line that stands alone, then what the signature can't say: errors, units, cancellation, complexity.

Bad:

```swift
public func finish() -> Body
```

Good:

```swift
/// Closes the form and returns its body.
public consuming func finish() -> Body
```

### No type of a dependency is in a public signature: only `Matter` is imported with `public import`.

`dependencies-stay-out-of-the-interface`: A public import makes each breaking change of that package one of this library too.

**How to fix:** Use a plain `import`, and give the value a type of this library.

Bad:

```swift
public import SPAKE2Plus
```

Good:

```swift
import SPAKE2Plus
```

## dependencies

What the library imports. Read before you add an `import` to `Sources`.

### Every file of `Sources` is Swift, and packages come from Apple, swiftlang or this account only.

`library-is-pure-swift`: It is what the README promises. Packages of Apple and swiftlang are trusted, whatever language they contain; code of anyone else is not taken in.

**How to fix:** Write it in Swift. If it is a protocol of its own, give it a package of its own in this account. A framework of the system, such as CoreBluetooth, goes in a product that is only about it, never in `Matter`.

Bad:

```swift
.package(url: "https://github.com/stasel/WebRTC", from: "150.0.0")
```

Good:

```swift
.package(url: "https://github.com/apple/swift-nio", from: "2.106.0")
```

### Each target imports only what `Budget.swift` allows it, and never Foundation.

`imports-stay-within-budget`: Each import becomes the user's problem: version conflicts, build time and platforms that stop working. `Matter` does no I/O, and its imports show it.

**How to fix:** Write the small part you need. A new dependency is the maintainer's decision, made in `Budget.swift` and `CONSTRAINTS.md`.

Bad:

```swift
import Foundation
```

Good:

```swift
import Crypto
```

### `Package.swift` pins no dependency to an exact version, a branch or a revision.

`dependencies-accept-new-versions`: An app has one version of each package. A pin stops every user from taking a fix, and only this library can lift it.

**How to fix:** Use `from:` with the oldest version that works, or a range for a package with many major versions.

Bad:

```swift
.package(url: "https://github.com/apple/swift-http-types.git", exact: "1.5.1")
```

Good:

```swift
.package(url: "https://github.com/apple/swift-http-types.git", from: "1.5.1")
```

## testing

Swift Testing, and no silenced tests. Read before you add or skip a test.

### Tests use Swift Testing, not XCTest.

`tests-use-swift-testing`: One framework means one way to write and run a test.

**How to fix:** Use `@Suite`, `@Test`, `#expect` and `#require`.

Bad:

```swift
import XCTest
```

Good:

```swift
import Testing
```

### No test is disabled, and each known issue says what it is.

`tests-are-not-disabled`: A test that doesn't run looks exactly like a test that passes.

**How to fix:** Fix the test or delete it. For a bug that waits for a fix, use `withKnownIssue` with the reason first.

Bad:

```swift
@Test(.disabled()) func upload() {}
```

Good:

```swift
withKnownIssue("Server drops the last part, see issue 12") { … }
```
