/// What this library is allowed to take in. A change here is the maintainer's decision, and goes with `CONSTRAINTS.md`.
enum Budget {
    /// The modules that each target may import.
    static let imports: [String: Set<String>] = [
        "Matter": ["Crypto", "CryptoExtras", "SPAKE2Plus"],
        "MatterClusters": ["Matter"],
        "MatterNIO": ["Matter", "NIOCore", "NIOPosix", "MDNS", "MDNSNIO", "Darwin", "Glibc", "Musl"],
        "MatterTestCredentials": ["Matter"],
        "MatterTesting": ["Matter"],
    ]

    /// The enums whose cases are all there will ever be, for they are the values of a field of the protocol.
    static let closedEnums: Set<String> = [
        "AccessPrivilege", "EventPriority", "TLVTag", "TLVValue", "SetupPayload.Flow", "ColorControl.Mode",
        "ColorControl.HueDirection", "ColorControl.Movement", "ColorControl.Direction", "LevelControl.Direction",
    ]

    /// The modules whose types may appear in a public signature.
    static let publicImports: Set<String> = ["Matter"]

    /// The GitHub accounts that packages may come from.
    static let owners: Set<String> = ["apple", "swiftlang", "mackoj"]

    /// How many public symbols the handwritten code has at most. Each one is a promise, so a greater number is a decision too.
    static let publicSymbols = 1000
}
