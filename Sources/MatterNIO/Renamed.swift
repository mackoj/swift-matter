// What 0.5 had, so that the compiler says what to write instead. To remove in the next version that breaks something.

extension MulticastDiscovery {
    /// Gone: every discovery has ``close()``.
    @available(*, unavailable, renamed: "close()")
    public func shutdown() async {}
}
