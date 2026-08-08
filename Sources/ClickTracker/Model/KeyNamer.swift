import AppKit

/// Turns raw virtual key codes and modifier flags into something a human reads.
enum KeyNamer {

    // MARK: - Modifier keys

    /// A modifier key, identified by its physical key code so the left and right
    /// keys of a pair are counted separately.
    struct ModifierKey {
        let identity: KeyIdentity
        /// Device-dependent flag bit that is set while this specific key is held.
        /// `nil` for keys whose state is not reported per-side (caps lock, fn).
        let deviceMask: UInt?
    }

    // Device-dependent modifier masks from `IOKit/hidsystem/IOLLEvent.h`.
    private enum DeviceMask {
        static let leftControl: UInt = 0x0000_0001
        static let leftShift: UInt = 0x0000_0002
        static let rightShift: UInt = 0x0000_0004
        static let leftCommand: UInt = 0x0000_0008
        static let rightCommand: UInt = 0x0000_0010
        static let leftOption: UInt = 0x0000_0020
        static let rightOption: UInt = 0x0000_0040
        static let rightControl: UInt = 0x0000_2000
    }

    static let capsLockKeyCode: UInt16 = 57
    static let functionKeyCode: UInt16 = 63
    /// Keys that carry no ordinary character but are still part of what gets
    /// read as a command rather than as text.
    static let escapeKeyCode: UInt16 = 53
    static let returnKeyCode: UInt16 = 36
    static let enterKeyCode: UInt16 = 76

    private static let modifierKeys: [UInt16: ModifierKey] = [
        54: ModifierKey(identity: KeyIdentity(symbol: "⌘", name: "Right Command"), deviceMask: DeviceMask.rightCommand),
        55: ModifierKey(identity: KeyIdentity(symbol: "⌘", name: "Left Command"), deviceMask: DeviceMask.leftCommand),
        56: ModifierKey(identity: KeyIdentity(symbol: "⇧", name: "Left Shift"), deviceMask: DeviceMask.leftShift),
        60: ModifierKey(identity: KeyIdentity(symbol: "⇧", name: "Right Shift"), deviceMask: DeviceMask.rightShift),
        58: ModifierKey(identity: KeyIdentity(symbol: "⌥", name: "Left Option"), deviceMask: DeviceMask.leftOption),
        61: ModifierKey(identity: KeyIdentity(symbol: "⌥", name: "Right Option"), deviceMask: DeviceMask.rightOption),
        59: ModifierKey(identity: KeyIdentity(symbol: "⌃", name: "Left Control"), deviceMask: DeviceMask.leftControl),
        62: ModifierKey(identity: KeyIdentity(symbol: "⌃", name: "Right Control"), deviceMask: DeviceMask.rightControl),
        capsLockKeyCode: ModifierKey(identity: KeyIdentity(symbol: "⇪", name: "Caps Lock"), deviceMask: nil),
        functionKeyCode: ModifierKey(identity: KeyIdentity(symbol: "fn", name: "Function"), deviceMask: nil),
    ]

    static func modifierKey(forKeyCode keyCode: UInt16) -> ModifierKey? {
        modifierKeys[keyCode]
    }

    /// The `⌃⌥⇧⌘` prefix for a key press, in the order Apple prints shortcuts.
    static func modifierPrefix(_ flags: NSEvent.ModifierFlags) -> String {
        var prefix = ""
        if flags.contains(.control) { prefix += "⌃" }
        if flags.contains(.option) { prefix += "⌥" }
        if flags.contains(.shift) { prefix += "⇧" }
        if flags.contains(.command) { prefix += "⌘" }
        return prefix
    }

    // MARK: - Mouse buttons

    /// Mouse buttons have no virtual key code of their own, so they are given
    /// sentinels well clear of the 7-bit range real key codes occupy. This lets
    /// clicks share the counting and replay machinery with the keyboard.
    /// Drawn as glyphs rather than as the words `Click` and `R-Click`, which
    /// were the only spelled-out labels in a panel otherwise made of `⌘`, `⇧`
    /// and `⏎` - a word among symbols reads as something having gone wrong. The
    /// spelled-out names are untouched, so the statistics window and the CSV
    /// still say which button it was.
    enum Mouse {
        static let leftKeyCode: UInt16 = 0xF001
        static let rightKeyCode: UInt16 = 0xF002

        static let left = KeyIdentity(symbol: "🌀", name: "Left Click")
        static let right = KeyIdentity(symbol: "🔮", name: "Right Click")

        /// The glyphs a label ends in when the press was a click, held modifiers
        /// and all. Used to decide that a click opens a portal.
        static let symbols: Set<Character> = ["🌀", "🔮"]
    }

    // MARK: - Masked keys

    /// Stands in for a key press that was withheld, so a password shows as a
    /// row of `x` and nothing about the real key survives anywhere - not in the
    /// overlay, not in the tally, not in the replay, not in the CSV. Shares the
    /// sentinel range with the mouse buttons, clear of real key codes.
    enum Masked {
        static let keyCode: UInt16 = 0xF010
        static let identity = KeyIdentity(symbol: "x", name: "Masked")
    }

    // MARK: - Regular keys

    /// Keys that produce no useful character, or one that would render as blank.
    private static let namedKeys: [UInt16: KeyIdentity] = [
        36: KeyIdentity(symbol: "⏎", name: "Return"),
        76: KeyIdentity(symbol: "⌤", name: "Keypad Enter"),
        48: KeyIdentity(symbol: "⇥", name: "Tab"),
        49: KeyIdentity(symbol: "␣", name: "Space"),
        51: KeyIdentity(symbol: "⌫", name: "Delete"),
        117: KeyIdentity(symbol: "⌦", name: "Forward Delete"),
        53: KeyIdentity(symbol: "⎋", name: "Escape"),
        123: KeyIdentity(symbol: "←", name: "Left Arrow"),
        124: KeyIdentity(symbol: "→", name: "Right Arrow"),
        125: KeyIdentity(symbol: "↓", name: "Down Arrow"),
        126: KeyIdentity(symbol: "↑", name: "Up Arrow"),
        115: KeyIdentity(symbol: "↖", name: "Home"),
        119: KeyIdentity(symbol: "↘", name: "End"),
        116: KeyIdentity(symbol: "⇞", name: "Page Up"),
        121: KeyIdentity(symbol: "⇟", name: "Page Down"),
        71: KeyIdentity(symbol: "⌧", name: "Keypad Clear"),
        122: KeyIdentity(symbol: "F1", name: "F1"),
        120: KeyIdentity(symbol: "F2", name: "F2"),
        99: KeyIdentity(symbol: "F3", name: "F3"),
        118: KeyIdentity(symbol: "F4", name: "F4"),
        96: KeyIdentity(symbol: "F5", name: "F5"),
        97: KeyIdentity(symbol: "F6", name: "F6"),
        98: KeyIdentity(symbol: "F7", name: "F7"),
        100: KeyIdentity(symbol: "F8", name: "F8"),
        101: KeyIdentity(symbol: "F9", name: "F9"),
        109: KeyIdentity(symbol: "F10", name: "F10"),
        103: KeyIdentity(symbol: "F11", name: "F11"),
        111: KeyIdentity(symbol: "F12", name: "F12"),
        105: KeyIdentity(symbol: "F13", name: "F13"),
        107: KeyIdentity(symbol: "F14", name: "F14"),
        113: KeyIdentity(symbol: "F15", name: "F15"),
        106: KeyIdentity(symbol: "F16", name: "F16"),
        64: KeyIdentity(symbol: "F17", name: "F17"),
        79: KeyIdentity(symbol: "F18", name: "F18"),
        80: KeyIdentity(symbol: "F19", name: "F19"),
        90: KeyIdentity(symbol: "F20", name: "F20"),
    ]

    /// Spelled-out names for punctuation, so the statistics list reads as prose
    /// rather than a wall of symbols.
    private static let punctuationNames: [String: String] = [
        "`": "Backtick", "-": "Hyphen", "=": "Equals", "[": "Left Bracket",
        "]": "Right Bracket", "\\": "Backslash", ";": "Semicolon", "'": "Quote",
        ",": "Comma", ".": "Period", "/": "Slash",
    ]

    /// Resolves the key that was pressed, ignoring any held modifiers.
    ///
    /// Case is folded here on purpose: `a` and `A` are one key under one finger,
    /// so they belong on one row of the tally rather than two. What the overlay
    /// draws is a separate question - see `displaySymbol`.
    static func identity(keyCode: UInt16, characters: String?) -> KeyIdentity {
        if let named = namedKeys[keyCode] { return named }

        if let typed = printable(characters) {
            let symbol = typed.uppercased()
            return KeyIdentity(symbol: symbol, name: punctuationNames[symbol] ?? symbol)
        }

        return KeyIdentity(symbol: fallbackName(keyCode), name: fallbackName(keyCode))
    }

    /// What to show for a press: the character the key actually produced, so
    /// typing lowercase reads as lowercase and `⇧A` is visibly different from
    /// `a`. Counting goes through `identity` instead, which folds the two back
    /// together.
    static func displaySymbol(keyCode: UInt16, characters: String?, flags: NSEvent.ModifierFlags) -> String {
        if let named = namedKeys[keyCode] { return named.symbol }
        guard let typed = printable(characters) else { return fallbackName(keyCode) }

        // Shift is already baked into `charactersIgnoringModifiers`; caps lock
        // is documented as ignored, so a locked keyboard would report lowercase
        // for a key that typed a capital. Restating the case rather than
        // flipping it keeps this right either way, since applying it twice
        // lands in the same place.
        guard flags.contains(.capsLock) else { return typed }
        return flags.contains(.shift) ? typed.lowercased() : typed.uppercased()
    }

    /// The character a key produced, or `nil` when it would render as nothing:
    /// control characters and whitespace draw as an empty chip.
    private static func printable(_ characters: String?) -> String? {
        guard let characters, let scalar = characters.unicodeScalars.first,
              !CharacterSet.controlCharacters.contains(scalar),
              !CharacterSet.whitespaces.contains(scalar)
        else { return nil }
        return characters
    }

    private static func fallbackName(_ keyCode: UInt16) -> String {
        "Key \(keyCode)"
    }
}
