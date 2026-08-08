import AppKit

/// Holds the delegate for the process lifetime - `NSApplication.delegate` is a
/// weak reference and would otherwise drop it immediately.
@MainActor
private enum Launcher {
    static var delegate: AppDelegate?

    static func run() -> Never {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        application.delegate = delegate
        // Menu bar only: no Dock icon, no app menu, never steals focus.
        application.setActivationPolicy(.accessory)
        application.run()
        exit(EXIT_SUCCESS)
    }
}

// Top-level code always runs on the main thread.
MainActor.assumeIsolated { Launcher.run() }
