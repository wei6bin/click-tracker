import Foundation

/// A key equivalent, in the one form that can be compared between what a menu
/// advertises and what somebody actually pressed.
///
/// The two sides describe the same thing very differently. A menu reports a
/// character and a bitmask; an `NSEvent` reports characters and an option set.
/// Neither can be compared to the other until both have been reduced to this.
struct Chord: Hashable, Sendable {

    /// What was struck. A character where there is one, and a virtual key code
    /// where there is not - arrows, function keys and the like have no
    /// character worth matching on, only a place on the keyboard.
    enum Trigger: Hashable, Sendable {
        case character(Character)
        case virtualKey(UInt16)
    }

    var trigger: Trigger
    var command = false
    var shift = false
    var option = false
    var control = false

    /// True when at least one modifier that makes a shortcut a shortcut is
    /// held. Shift alone is not one: `⇧a` is a capital A, not a command.
    var isShortcut: Bool { command || option || control }

    // MARK: - From a menu

    /// The bits a menu uses to describe its own key equivalent.
    ///
    /// Command is the odd one out, and is the single easiest thing here to get
    /// backwards: every other modifier is present when its bit is set, while
    /// command is present unless bit 3 is. A menu item with no modifier bits at
    /// all is a plain command shortcut, not an unmodified key.
    private enum MenuModifier {
        static let shift = 1 << 0
        static let option = 1 << 1
        static let control = 1 << 2
        static let noCommand = 1 << 3
    }

    init(character: Character, menuModifiers: Int) {
        self.init(trigger: .character(Chord.normalise(character)), menuModifiers: menuModifiers)
    }

    init(virtualKey: UInt16, menuModifiers: Int) {
        self.init(trigger: .virtualKey(virtualKey), menuModifiers: menuModifiers)
    }

    private init(trigger: Trigger, menuModifiers: Int) {
        self.trigger = trigger
        command = menuModifiers & MenuModifier.noCommand == 0
        shift = menuModifiers & MenuModifier.shift != 0
        option = menuModifiers & MenuModifier.option != 0
        control = menuModifiers & MenuModifier.control != 0
    }

    // MARK: - From a press

    /// - Parameters:
    ///   - characters: what the key types with every modifier but shift ignored,
    ///     which is `NSEvent.charactersIgnoringModifiers`.
    ///   - keyCode: where the press landed, used when there is no character to
    ///     match on.
    init(characters: String?, keyCode: UInt16, command: Bool, shift: Bool, option: Bool, control: Bool) {
        trigger = Chord.trigger(for: characters, keyCode: keyCode)
        self.command = command
        self.shift = shift
        self.option = option
        self.control = control
    }

    /// A character if there is a real one, and the key's place otherwise.
    ///
    /// Arrows and function keys do come back as characters, but as codepoints in
    /// a private-use block that means nothing outside AppKit. Matching on those
    /// would work right up until the menu described the same key by its code.
    static func trigger(for characters: String?, keyCode: UInt16) -> Trigger {
        guard let character = characters?.first, isPrintable(character) else { return .virtualKey(keyCode) }
        return .character(normalise(character))
    }

    /// Shift is already carried as a flag, so the character it produced must not
    /// carry it a second time: otherwise `⇧⌘S` looks for `S` while the menu
    /// offers `s`, and no shortcut with a shift in it ever matches.
    private static func normalise(_ character: Character) -> Character {
        character.lowercased().first ?? character
    }

    private static func isPrintable(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return true }
        // The private-use block AppKit puts arrows and function keys in, and the
        // control range that a menu uses for tab, return, escape and delete.
        return !(0xF700...0xF8FF).contains(scalar.value) && scalar.value >= 0x20 && scalar.value != 0x7F
    }
}
