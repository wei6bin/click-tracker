import CoreGraphics

/// A mouse click, as the thing that draws it needs to know it.
///
/// Deliberately not a `Keystroke`. A keystroke is something to count, tally and
/// replay, and it carries no idea of place because where a key is pressed means
/// nothing. A click is the opposite: the whole point of drawing one is *where*
/// it landed, and none of that belongs in the tally.
struct ClickEvent: Equatable {

    enum Button: Equatable {
        case left
        case right
    }

    var button: Button

    /// Screen coordinates as AppKit reports them: the origin is the bottom left
    /// of the primary display and y increases upward, which is upside down from
    /// how anything gets drawn.
    var location: CGPoint

    /// The modifiers held as the click landed, already written out (`⇧⌘`), or
    /// empty for a plain click. A shift-click and a click are the same event to
    /// the app underneath and completely different actions to whoever is
    /// watching, so this is the difference worth showing.
    var modifiers: String

    var isPlain: Bool { modifiers.isEmpty }
}
