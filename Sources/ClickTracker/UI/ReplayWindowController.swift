import AppKit
import SwiftUI

/// The replay window. The engine is loaded from the session each time the
/// window is shown, so a replay always covers everything typed up to that point
/// rather than a snapshot from whenever the window was first built.
@MainActor
final class ReplayWindowController: NSObject, NSWindowDelegate {

    private let session: Session
    private let settings: AppSettings
    private let engine = ReplayEngine()
    private var window: NSWindow?

    init(session: Session, settings: AppSettings) {
        self.session = session
        self.settings = settings
        super.init()
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window

        reload()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func reload() {
        engine.load(from: session.timeline)
    }

    private func makeWindow() -> NSWindow {
        let view = ReplayView(
            session: session,
            engine: engine,
            settings: settings,
            onReload: { [weak self] in self?.reload() }
        )

        let window = SilentKeyWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Replay"
        window.contentViewController = NSHostingController(rootView: view)
        window.isReleasedWhenClosed = false
        window.delegate = self

        // The hosting controller resolves the content's ideal size down to its
        // minimum, so the opening size is set explicitly.
        window.setContentSize(NSSize(width: 860, height: 520))
        window.center()
        window.setFrameAutosaveName("ReplayWindow")
        return window
    }

    /// Playback runs on a timer; leaving it running behind a closed window
    /// would burn a wakeup sixty times a second for nothing.
    func windowWillClose(_ notification: Notification) {
        engine.stop()
    }
}
