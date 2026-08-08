import AppKit
import ApplicationServices

/// Watches every key press system-wide.
///
/// This needs the Accessibility permission; without it the global monitors are
/// installed but never fire, so `start()` is only called once the process is
/// trusted. Monitors are read-only - they observe events, they cannot alter or
/// swallow them.
@MainActor
final class KeyMonitor {

    /// Called on the main thread for each physical key press. Key repeats from
    /// holding a key down are not reported: one press is one press.
    var onKeystroke: ((Keystroke) -> Void)?

    /// Called for each mouse click, alongside `onKeystroke`, carrying the one
    /// thing a `Keystroke` deliberately has no room for: where it happened.
    var onClick: ((ClickEvent) -> Void)?

    /// Consulted for every key, so a password never becomes a `Keystroke` in
    /// the first place. Masking here rather than at each display is what keeps
    /// it out of the tally, the replay and the CSV as well as off the overlay.
    private let mask: MaskPolicy

    private var monitors: [Any] = []
    private var capsLockIsOn = false

    init(mask: MaskPolicy) {
        self.mask = mask
    }

    var isRunning: Bool { !monitors.isEmpty }

    /// Reads no state of its own, so it is safe to ask from anywhere - including
    /// a default argument, which is evaluated outside the main actor.
    nonisolated static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Asks the system to show the "grant Accessibility access" alert.
    static func requestTrust() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func start() {
        guard !isRunning else { return }
        capsLockIsOn = NSEvent.modifierFlags.contains(.capsLock)

        let mask: NSEvent.EventTypeMask = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown]

        // Global monitors never see events routed to our own windows, so a local
        // monitor covers the case where the statistics window has focus.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    // MARK: - Event handling

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .keyDown:
            guard !event.isARepeat else { return }
            guard mask.refresh() == nil else { return emitMasked() }

            // `charactersIgnoringModifiers` drops every modifier except shift,
            // which is exactly the distinction worth showing: `a` and `⇧A`.
            let typed = event.charactersIgnoringModifiers
            let identity = KeyNamer.identity(keyCode: event.keyCode, characters: typed)
            let label = KeyNamer.modifierPrefix(event.modifierFlags)
                + KeyNamer.displaySymbol(keyCode: event.keyCode, characters: typed, flags: event.modifierFlags)
            onKeystroke?(Keystroke(
                identity: identity,
                keyCode: event.keyCode,
                label: label,
                isModifierOnly: false,
                typed: typed,
                chord: Chord(
                    // The key's unmodified character rather than what it just
                    // typed: a menu describes Zoom In as `.` with a shift bit,
                    // while the press that invokes it types `>`.
                    characters: KeyLayout.shared.unshiftedCharacter(forKeyCode: event.keyCode) ?? typed,
                    keyCode: event.keyCode,
                    command: event.modifierFlags.contains(.command),
                    shift: event.modifierFlags.contains(.shift),
                    option: event.modifierFlags.contains(.option),
                    control: event.modifierFlags.contains(.control)
                )
            ))

        case .flagsChanged:
            // Modifiers are dropped rather than masked while withholding: a run
            // of `⇧` chips would map out exactly where the capitals fall.
            guard mask.refresh() == nil else { return }
            guard let modifier = KeyNamer.modifierKey(forKeyCode: event.keyCode), isPress(event, modifier) else { return }
            onKeystroke?(Keystroke(
                identity: modifier.identity,
                keyCode: event.keyCode,
                label: heldModifierLabel(event, modifier),
                isModifierOnly: true
            ))

        case .leftMouseDown:
            emitClick(KeyNamer.Mouse.left, keyCode: KeyNamer.Mouse.leftKeyCode, button: .left, event: event)

        case .rightMouseDown:
            emitClick(KeyNamer.Mouse.right, keyCode: KeyNamer.Mouse.rightKeyCode, button: .right, event: event)

        default:
            break
        }
    }

    /// One press, one `x`, carrying nothing about which key it was. Mouse
    /// clicks are left alone: where you clicked is not what you typed.
    private func emitMasked() {
        onKeystroke?(Keystroke(
            identity: KeyNamer.Masked.identity,
            keyCode: KeyNamer.Masked.keyCode,
            label: KeyNamer.Masked.identity.symbol,
            isModifierOnly: false
        ))
    }

    /// A click carries its held modifiers the same way a key press does, so a
    /// ⌘-click reads as one action rather than two unrelated ones.
    ///
    /// Clicks are never withheld, so there is no masking check here. Where you
    /// clicked is not what you typed: a password is entered at the keyboard, and
    /// a run of click positions gives away nothing about it. That is also why
    /// the location can be reported at all.
    private func emitClick(_ identity: KeyIdentity, keyCode: UInt16, button: ClickEvent.Button, event: NSEvent) {
        let modifiers = KeyNamer.modifierPrefix(event.modifierFlags)
        onKeystroke?(Keystroke(
            identity: identity,
            keyCode: keyCode,
            label: modifiers + identity.symbol,
            isModifierOnly: false
        ))
        // `NSEvent.mouseLocation` rather than the event's own coordinates: a
        // global monitor's events have no window to be relative to, and this is
        // where the pointer is at the moment the button went down anyway.
        onClick?(ClickEvent(button: button, location: NSEvent.mouseLocation, modifiers: modifiers))
    }

    /// Shows every modifier currently held, not just the one that changed, so
    /// building up `⇧` → `⇧⌘` → `⇧⌘A` reads as one growing shortcut.
    private func heldModifierLabel(_ event: NSEvent, _ modifier: KeyNamer.ModifierKey) -> String {
        // Caps lock and fn are not part of shortcut notation, so they always
        // stand alone rather than borrowing whatever else is held down.
        guard event.keyCode != KeyNamer.capsLockKeyCode, event.keyCode != KeyNamer.functionKeyCode else {
            return modifier.identity.symbol
        }
        let held = KeyNamer.modifierPrefix(event.modifierFlags)
        return held.isEmpty ? modifier.identity.symbol : held
    }

    /// `flagsChanged` fires on both press and release; only the press counts.
    private func isPress(_ event: NSEvent, _ modifier: KeyNamer.ModifierKey) -> Bool {
        switch event.keyCode {
        case KeyNamer.capsLockKeyCode:
            // Caps lock reports lock state, not key state - every flip of that
            // state is exactly one press of the key.
            let isOn = event.modifierFlags.contains(.capsLock)
            guard isOn != capsLockIsOn else { return false }
            capsLockIsOn = isOn
            return true

        case KeyNamer.functionKeyCode:
            return event.modifierFlags.contains(.function)

        default:
            guard let mask = modifier.deviceMask else { return false }
            // Device-dependent bits tell the left key apart from the right one.
            return event.modifierFlags.rawValue & mask != 0
        }
    }
}
