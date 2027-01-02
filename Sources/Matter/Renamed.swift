// What 0.5 had, so that the compiler says what to write instead. To remove in the next version that breaks something.

extension MatterController {
    /// Gone: a controller works from its creation.
    @available(*, unavailable, message: "creating a controller starts it: add 'await' and remove this call")
    public func start() {}
}

extension MatterDevice {
    /// Gone: a device works from its creation.
    @available(*, unavailable, message: "creating a device starts it: remove this call")
    public func start() {}
}
