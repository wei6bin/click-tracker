import ApplicationServices
import Foundation

/// Reads another app's menu bar and writes down what each of its shortcuts is
/// called.
///
/// This is the one part of the app that reaches into another process for
/// something other than a key press, and it is slow in a way nothing else here
/// is: every attribute is a round trip, and the app being asked may be busy or
/// wedged. So it never runs on the main thread, it works to a timeout, and it
/// stops after a fixed number of items.
enum MenuBarScanner {

    /// How long to wait on any one app before giving up on it.
    ///
    /// A beachballed app would otherwise hold this open indefinitely. Missing a
    /// shortcut name costs nothing; the chip already says `⇧⌘S`, and the name
    /// was only ever going to be an improvement on that.
    private static let timeout: Float = 0.8

    /// Blocking, and deliberately not `@MainActor`: call it off the main thread.
    static func index(forProcess pid: pid_t) -> ShortcutIndex {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)

        guard let bar = AXMenuNode(element: app).child(kAXMenuBarAttribute) else { return ShortcutIndex() }
        return ShortcutIndex.build(from: bar)
    }
}

/// One accessibility element, read as a menu entry.
struct AXMenuNode: MenuNode {

    let element: AXUIElement

    var title: String? {
        guard let title: String = attribute(kAXTitleAttribute) else { return nil }
        return title.trimmingCharacters(in: .whitespaces).isEmpty ? nil : title
    }

    /// The key equivalent this item advertises, if it has one.
    ///
    /// The character comes first and the virtual key is the fallback, matching
    /// how a press is read: a menu describes `⌘S` by its character and `⌘←` by
    /// its position, and the two have to be reduced the same way on both sides
    /// or nothing with an arrow in it would ever match.
    var chord: Chord? {
        let modifiers: Int = attribute(kAXMenuItemCmdModifiersAttribute) ?? 0

        if let character: String = attribute(kAXMenuItemCmdCharAttribute),
           case .character(let value) = Chord.trigger(for: character, keyCode: 0) {
            return Chord(character: value, menuModifiers: modifiers)
        }
        guard let virtualKey: Int = attribute(kAXMenuItemCmdVirtualKeyAttribute) else { return nil }
        return Chord(virtualKey: UInt16(truncatingIfNeeded: virtualKey), menuModifiers: modifiers)
    }

    var children: [AXMenuNode] {
        guard let values = rawAttribute(kAXChildrenAttribute) as? [AXUIElement] else { return [] }
        return values.map { AXMenuNode(element: $0) }
    }

    func child(_ name: String) -> AXMenuNode? {
        guard let value = rawAttribute(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXMenuNode(element: value as! AXUIElement)
    }

    private func attribute<T>(_ name: String) -> T? {
        rawAttribute(name) as? T
    }

    private func rawAttribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
