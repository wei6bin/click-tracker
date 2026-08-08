import AppKit
import SwiftUI

/// Shown until macOS trusts the app to observe keyboard events. Nothing can be
/// tracked before then, so this is the whole app until the switch is flipped.
@MainActor
final class PermissionWindowController {

    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func close() {
        window?.close()
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let window = SilentKeyWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "ClickTracker"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: PermissionView())
        window.center()
        return window
    }
}

private struct PermissionView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.tint)

            Text("ClickTracker needs Accessibility access")
                .font(.system(size: 17, weight: .semibold))

            Text("macOS only lets trusted apps observe keystrokes. Enable **ClickTracker** under Privacy & Security › Accessibility, and tracking starts immediately - no restart needed.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)

            HStack(spacing: 10) {
                Button("Open System Settings") {
                    KeyMonitor.openAccessibilitySettings()
                }
                .keyboardShortcut(.defaultAction)

                Button("Show the Prompt Again") {
                    KeyMonitor.requestTrust()
                }
            }
            .padding(.top, 4)
        }
        .padding(.top, 34)
        .padding(.bottom, 28)
        // The hosting controller sizes the window from this view's ideal size,
        // so the window's dimensions are set here rather than on NSWindow.
        .frame(width: 460)
    }
}
