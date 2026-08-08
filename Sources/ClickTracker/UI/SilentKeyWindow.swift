import AppKit

/// A window that stays quiet when a key press reaches it unhandled.
///
/// A key event that nobody in the responder chain claims ends at
/// `noResponder(for:)`, whose default is to ring the system alert. In an app
/// whose windows are meant to be watched rather than typed into, that turns
/// every keystroke into a beep. Only the beep is suppressed - key handling is
/// otherwise untouched, so text fields and buttons behave normally.
final class SilentKeyWindow: NSWindow {
    override func noResponder(for eventSelector: Selector) {
        // Deliberately silent.
    }
}
