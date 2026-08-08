import Foundation

/// What Vim's keys are called.
///
/// Kept apart from the reader that walks them so the vocabulary can be read,
/// argued with and corrected on its own. Everything here is what the key does
/// in Neovim's default bindings; a user's own mappings are not knowable from
/// outside, and a wrong name is worse than none, so anything unrecognised is
/// left unnamed rather than guessed at.
enum VimVocabulary {

    /// Something an operator can be applied to, said two ways: as a noun for
    /// `dw`, and as a destination for a bare `w`.
    struct Motion {
        var noun: String
        var plural: String?
        var move: String

        init(_ noun: String, plural: String? = nil, move: String) {
            self.noun = noun
            self.plural = plural
            self.move = move
        }

        func named(count: Int) -> String {
            guard count > 1 else { return noun }
            guard let plural else { return "\(noun) ×\(count)" }
            return "\(count) \(plural)"
        }
    }

    /// The verbs. Two-character entries are the `g` forms, which is why this is
    /// keyed by string rather than character.
    static let operators: [String: String] = [
        "d": "delete",
        "c": "change",
        "y": "yank",
        ">": "indent",
        "<": "outdent",
        "=": "format",
        "!": "filter",
        "gu": "lowercase",
        "gU": "uppercase",
        "g~": "swap case",
        "gq": "wrap",
    ]

    /// Where a motion goes, and what it covers when an operator is waiting.
    static let motions: [String: Motion] = [
        "w": Motion("word", plural: "words", move: "next word"),
        "W": Motion("WORD", plural: "WORDs", move: "next WORD"),
        "b": Motion("word back", plural: "words back", move: "previous word"),
        "B": Motion("WORD back", plural: "WORDs back", move: "previous WORD"),
        "e": Motion("to word end", move: "end of word"),
        "E": Motion("to WORD end", move: "end of WORD"),
        "ge": Motion("back to word end", move: "end of previous word"),
        "$": Motion("to end of line", move: "end of line"),
        "0": Motion("to start of line", move: "start of line"),
        "^": Motion("to first non-blank", move: "first non-blank"),
        "g_": Motion("to last non-blank", move: "last non-blank"),
        "gg": Motion("to first line", move: "first line"),
        "G": Motion("to last line", move: "last line"),
        "}": Motion("paragraph", plural: "paragraphs", move: "next paragraph"),
        "{": Motion("paragraph back", plural: "paragraphs back", move: "previous paragraph"),
        ")": Motion("sentence", plural: "sentences", move: "next sentence"),
        "(": Motion("sentence back", plural: "sentences back", move: "previous sentence"),
        "h": Motion("character left", plural: "characters left", move: "left"),
        "l": Motion("character right", plural: "characters right", move: "right"),
        "j": Motion("line down", plural: "lines down", move: "down"),
        "k": Motion("line up", plural: "lines up", move: "up"),
        "+": Motion("line down", move: "down to first non-blank"),
        "-": Motion("line up", move: "up to first non-blank"),
        "%": Motion("to match", move: "matching bracket"),
        "H": Motion("to top of screen", move: "top of screen"),
        "M": Motion("to middle of screen", move: "middle of screen"),
        "L": Motion("to bottom of screen", move: "bottom of screen"),
        "n": Motion("to next match", move: "next match"),
        "N": Motion("to previous match", move: "previous match"),
        "*": Motion("to next word under cursor", move: "next word under cursor"),
        "#": Motion("to previous word under cursor", move: "previous word under cursor"),
        "``": Motion("to mark", move: "mark"),
    ]

    /// Motions that take a character after them: `f)` is "to the next `)`".
    static let characterSearches: [Character: String] = [
        "f": "to",
        "F": "back to",
        "t": "before",
        "T": "back before",
    ]

    /// The nouns of a text object. `iw` is the word without its whitespace,
    /// `aw` the word with it.
    static let textObjects: [Character: String] = [
        "w": "word",
        "W": "WORD",
        "s": "sentence",
        "p": "paragraph",
        "\"": "quotes",
        "'": "single quotes",
        "`": "backticks",
        "(": "parentheses", "b": "parentheses", ")": "parentheses",
        "[": "brackets", "]": "brackets",
        "{": "braces", "B": "braces", "}": "braces",
        "<": "angle brackets", ">": "angle brackets",
        "t": "tag",
    ]

    /// Commands that stand on their own, needing neither operator nor motion.
    static let commands: [String: String] = [
        "x": "delete character",
        "X": "delete character back",
        "D": "delete to end of line",
        "C": "change to end of line",
        "Y": "yank line",
        "s": "substitute character",
        "S": "substitute line",
        "p": "paste after",
        "P": "paste before",
        "u": "undo",
        "U": "undo line",
        ".": "repeat",
        "J": "join lines",
        "gJ": "join lines, no space",
        "~": "swap case",
        "i": "insert",
        "I": "insert at first non-blank",
        "a": "append",
        "A": "append at end of line",
        "o": "open line below",
        "O": "open line above",
        "gi": "insert where you left off",
        "v": "visual",
        "V": "visual line",
        "gv": "reselect",
        "R": "replace mode",
        "ZZ": "write and quit",
        "ZQ": "quit without writing",
        "zz": "centre line",
        "zt": "line to top",
        "zb": "line to bottom",
        "za": "toggle fold",
        "zR": "open all folds",
        "zM": "close all folds",
        "g;": "back to last change",
        "g,": "forward to last change",
    ]

    /// The control chords. Separate because a terminal sends these as ordinary
    /// keys with a control flag, and because Vim's are nothing like an app's.
    static let controls: [Character: String] = [
        "r": "redo",
        "o": "jump back",
        "i": "jump forward",
        "d": "half page down",
        "u": "half page up",
        "f": "page down",
        "b": "page up",
        "e": "scroll down a line",
        "y": "scroll up a line",
        "v": "visual block",
        "a": "increment",
        "x": "decrement",
        "w": "window",
        "]": "jump to tag",
        "^": "alternate file",
        "g": "file info",
    ]

    /// The window commands, after `⌃w`.
    static let windows: [Character: String] = [
        "s": "split window", "S": "split window", "v": "split window vertically",
        "w": "next window", "W": "previous window", "q": "close window", "c": "close window",
        "o": "close other windows", "h": "window left", "j": "window down",
        "k": "window up", "l": "window right", "=": "balance windows",
        "x": "swap windows", "T": "window to new tab",
    ]

    /// Ex commands worth naming. Anything else is reported as an ex command
    /// without a guess at what it does.
    static let exCommands: [String: String] = [
        "w": "write", "w!": "write, forced", "wa": "write all",
        "q": "quit", "q!": "quit, discarding changes", "qa": "quit all",
        "qa!": "quit all, discarding changes", "wq": "write and quit",
        "wqa": "write all and quit", "x": "write and quit", "xa": "write all and quit",
        "e": "edit", "e!": "reload, discarding changes", "bn": "next buffer",
        "bp": "previous buffer", "bd": "close buffer", "noh": "clear search highlight",
        "nohl": "clear search highlight", "nohlsearch": "clear search highlight",
    ]
}
