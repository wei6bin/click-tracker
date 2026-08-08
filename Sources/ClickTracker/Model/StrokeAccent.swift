import CoreGraphics

/// How hard a key lands, and which way it throws the panel.
///
/// Read off the overlay label rather than the key code, and that is the point
/// rather than a shortcut. A withheld key reaches the overlay as a plain `x`
/// with no key code and no modifiers left on it, so it classifies as an
/// ordinary letter and animates like one. Anything that varied the animation by
/// key identity would put the shape of a password back on screen after the
/// masking had just taken it off - a run of implosions says where the
/// corrections fell as plainly as the keys themselves would.
enum StrokeAccent: Equatable {
    /// A letter or a digit: most of what gets typed.
    case light
    /// A modifier, or a key pressed with one held. Lands with weight.
    case heavy
    /// Delete. Pulls inward instead of pushing out.
    case erase
    /// A mouse button. Opens a ring.
    case click

    private static let modifierSymbols: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
    private static let eraseSymbols: Set<Character> = ["⌫", "⌦"]

    init(label: String, isModifierOnly: Bool) {
        if isModifierOnly {
            self = .heavy
        } else if let last = label.last, KeyNamer.Mouse.symbols.contains(last) {
            // Checked before the modifier prefix, so a ⌘-click still opens a
            // ring rather than landing as a shortcut.
            self = .click
        } else if let last = label.last, Self.eraseSymbols.contains(last) {
            // Same reason: `⌥⌫` is a delete before it is a shortcut.
            self = .erase
        } else if label.count > 1, let first = label.first, Self.modifierSymbols.contains(first) {
            // `⌘S` is a shortcut and lands like one. A bare `S` does not.
            self = .heavy
        } else {
            self = .light
        }
    }

    /// The kick this key gives the stack of keys, in points, at full intensity.
    /// Positive pushes the stack down, the way a struck thing gives; the erase
    /// pulls it up, toward the key that is eating.
    var jostle: CGFloat {
        switch self {
        case .light: 2.5
        case .heavy: 5.5
        case .erase: -3.5
        case .click: 3
        }
    }
}
