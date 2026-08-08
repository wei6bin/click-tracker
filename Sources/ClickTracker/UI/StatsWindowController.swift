import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The "how many times did I press each key" window.
@MainActor
final class StatsWindowController {

    private let session: Session
    private var window: NSWindow?

    init(session: Session) {
        self.session = session
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window

        // `activate()` is the cooperative-activation API; the older
        // `ignoringOtherApps:` form is disregarded on macOS 14+, which left the
        // window buried behind whatever app was in front. `orderFrontRegardless`
        // covers the case where the system declines to activate us at all.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let view = StatsView(
            session: session,
            onReset: { [weak self] in self?.confirmReset() },
            onExport: { [weak self] in self?.exportCSV() }
        )

        let window = SilentKeyWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Key Statistics"
        window.contentViewController = NSHostingController(rootView: view)
        window.isReleasedWhenClosed = false

        // The hosting controller resolves the content's ideal size down to its
        // minimum, so the opening size is set explicitly. The autosaved frame,
        // if there is one, is restored after and wins.
        window.setContentSize(NSSize(width: 760, height: 580))
        window.center()
        window.setFrameAutosaveName("StatsWindow")
        return window
    }

    // MARK: - Actions

    private func confirmReset() {
        guard let window else { return }

        let alert = NSAlert()
        alert.messageText = "Reset key counts?"
        alert.informativeText = "This starts a new session. The current counts are discarded."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            MainActor.assumeIsolated { self?.session.reset() }
        }
    }

    private func exportCSV() {
        guard let window else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "key-counts.csv"
        panel.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url, let self else { return }
                do {
                    try self.session.exportCSV().write(to: url, atomically: true, encoding: .utf8)
                } catch {
                    self.presentError(error)
                }
            }
        }
    }

    private func presentError(_ error: Error) {
        let alert = NSAlert(error: error)
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
