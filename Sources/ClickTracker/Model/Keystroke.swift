import Foundation

/// A physical key on the keyboard, used as the identity for counting.
///
/// `symbol` is the compact glyph shown in the overlay (`␣`, `⌘`, `A`), while
/// `name` is the spelled-out form shown in the statistics window
/// (`Space`, `Left Command`, `A`).
struct KeyIdentity: Hashable {
    let symbol: String
    let name: String

    /// True when the symbol carries no extra information over the name.
    var isSelfDescribing: Bool { symbol == name }
}

/// A single physical key press.
struct Keystroke {
    /// The key that was pressed, without modifiers. This is what gets counted.
    let identity: KeyIdentity
    /// The virtual key code. Unlike the identity this says *where* on the
    /// keyboard the press landed, which is what the replay needs to light up.
    let keyCode: UInt16
    /// The overlay label, including any held modifiers (`⌘⇧S`).
    let label: String
    /// True when the press was a modifier key itself (`⇧`, `⌘`, `fn`, …).
    let isModifierOnly: Bool
    /// What the key actually typed, shift applied - which is what Vim reads,
    /// since `d` and `D` are two different commands. `nil` for keys that type
    /// nothing at all.
    var typed: String?
    /// The press reduced to a form a menu's key equivalent can be compared
    /// against, so `⇧⌘S` can be shown as what it does. Built here rather than
    /// later because only the monitor has the event it takes to build it.
    var chord: Chord?
}

/// A press with its place in the session, used to replay the session back.
struct TimedKeystroke {
    let keyCode: UInt16
    let label: String
    /// Seconds since the session started.
    let offset: TimeInterval
}

/// One chip in the overlay. Consecutive presses of the same key collapse into a
/// single chip with a repeat count, the way a key repeat reads to a human.
struct DisplayStroke: Identifiable {
    let id: Int
    let label: String
    let isModifierOnly: Bool
    var repeatCount: Int
    /// What this shortcut is called in the app it was pressed in, once that has
    /// been looked up. Arrives after the chip is already on screen, and stays
    /// `nil` for the great many presses that are not shortcuts at all.
    var action: String?
}
