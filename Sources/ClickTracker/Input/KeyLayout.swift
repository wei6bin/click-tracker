import Carbon.HIToolbox
import Foundation

/// What a key types with nothing held down.
///
/// Menus describe a key equivalent as the unshifted character plus a shift bit:
/// Zoom In is `.` with shift, not `>`. A press reports the opposite - the
/// character *after* shift has been applied. Folding case bridges that for
/// letters and not at all for anything else, so `⇧⌘.` would look for `>`, find
/// nothing, and quietly never be named.
///
/// So the character is taken from the key's position instead, which is the same
/// thing the menu is describing. This also removes the need to fold case: the
/// unshifted form of the S key is `s` on any layout that has one.
@MainActor
final class KeyLayout {

    static let shared = KeyLayout()

    private var layout: Data?
    private var isStale = true

    private init() {
        // The user can change layout at any moment, and a cached AZERTY table
        // would name every shortcut after the wrong key.
        DistributedNotificationCenter.default.addObserver(
            self,
            selector: #selector(inputSourceChanged),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil
        )
    }

    /// The character this key types unmodified, or `nil` when it types none -
    /// arrows, function keys and the like, which a menu describes by position
    /// too.
    func unshiftedCharacter(forKeyCode keyCode: UInt16) -> String? {
        guard let layout = currentLayout() else { return nil }

        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)

        let status = layout.withUnsafeBytes { raw -> OSStatus in
            guard let table = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return -1 }
            return UCKeyTranslate(
                table,
                keyCode,
                UInt16(kUCKeyActionDisplay),
                0, // no modifiers: this is the whole point
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                characters.count,
                &length,
                &characters
            )
        }

        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }

    private func currentLayout() -> Data? {
        if isStale {
            layout = Self.readCurrentLayout()
            isStale = false
        }
        return layout
    }

    private static func readCurrentLayout() -> Data? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    }

    /// Deliberately not assuming the main thread. A distributed notification is
    /// posted by another process, and asserting an isolation the system never
    /// promised would turn changing keyboard layout into a crash.
    @objc private nonisolated func inputSourceChanged() {
        Task { @MainActor [weak self] in self?.isStale = true }
    }
}
