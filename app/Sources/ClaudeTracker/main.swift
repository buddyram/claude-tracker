import AppKit

// Classic AppKit entry point. We're on the main thread at process start, so
// assumeIsolated is valid; it lets us touch the @MainActor AppDelegate.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate          // NSApplication.delegate is weak...
    app.run()                        // ...but run() blocks, keeping `delegate` alive
}
