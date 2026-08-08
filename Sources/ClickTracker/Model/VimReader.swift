import Foundation

/// One key as Vim sees it.
struct VimKey: Equatable {
    var character: Character
    var control = false

    var isEscape: Bool { character == "\u{1B}" || (control && character == "[") }
    var isReturn: Bool { character == "\r" || character == "\n" }
}

/// Reads a stream of key presses as Vim commands, and says what each one does.
///
/// Vim is not a set of shortcuts, it is a small language, and that is the whole
/// difficulty: `d` is not a command, it is a verb waiting for an object, and
/// what any key means depends on the mode and on everything before it. So this
/// is a state machine rather than a lookup, and it names a command only once the
/// command is complete - `ciw` says nothing at `c`, nothing at `i`, and "change
/// inner word" at `w`.
///
/// It sees only what was typed, which means two limits worth being honest about.
/// A user's own mappings are invisible from outside and are never guessed at.
/// And a mode change this cannot see - one made by a mapping or a plugin -
/// leaves it a step behind until the next escape puts it right, which is why
/// escape resets everything unconditionally.
struct VimReader {

    enum Mode: Equatable {
        case normal
        case insert
        case visual
        /// Everything after `:`, `/` or `?`, until return or escape.
        case commandLine
    }

    /// A command that has finished, and what it is called.
    struct Reading: Equatable {
        var keys: String
        var name: String
    }

    private(set) var mode: Mode = .normal

    /// What is waiting on a further key. Each case carries the verb it is
    /// standing in for, where there is one, because a verb has to survive
    /// whatever comes between it and its object - `dgg` is a delete that has
    /// been waiting since before the `g`.
    private enum Pending: Equatable {
        case operatorVerb(String)
        /// `i` or `a` inside an operator, waiting for the object's noun.
        case textObject(verb: String, inner: Bool)
        /// `f`, `t`, `F` or `T`, waiting for the character to search for.
        case characterSearch(Character, verb: String?)
        /// `g`, `z`, `Z` or `⌃w`, waiting for the second half.
        case prefix(String, verb: String?)
        /// `"`, waiting for a register name.
        case register
        /// `r`, waiting for the replacement character.
        case replace
        /// `m`, `'` or `` ` ``, waiting for a mark name.
        case mark(Character)
    }

    private var pending: Pending?
    private var keys = ""
    private var count = 0
    private var operatorCount = 0
    /// What has been typed since `:`, `/` or `?`, and which of them opened it.
    private var line = ""
    private var opener: Character = ":"

    /// Feeds one key in, and gets back a name when a command completes.
    mutating func read(_ key: VimKey) -> Reading? {
        // Unconditional, from any mode and any half-finished command. This is
        // also the one repair for a mode change that happened out of sight.
        if key.isEscape {
            let alreadyIdle = mode == .normal && pending == nil && keys.isEmpty
            reset()
            mode = .normal
            return alreadyIdle ? nil : Reading(keys: "⎋", name: "normal mode")
        }

        switch mode {
        case .insert: return nil
        case .commandLine: return readCommandLine(key)
        case .normal, .visual: return readCommand(key)
        }
    }

    /// Puts the reader back to a known state - on losing focus, say, where the
    /// next key may be part of something this never saw the start of.
    mutating func resync() {
        reset()
        mode = .normal
    }

    // MARK: - The command line

    private mutating func readCommandLine(_ key: VimKey) -> Reading? {
        guard key.isReturn else {
            line.append(key.character)
            return nil
        }
        let typed = line
        let opened = opener
        reset()
        mode = .normal

        guard opened == ":" else {
            let direction = opened == "/" ? "search" : "search back"
            return Reading(keys: "\(opened)\(typed)", name: typed.isEmpty ? direction : "\(direction) for \(typed)")
        }
        return Reading(
            keys: ":\(typed)",
            name: VimVocabulary.exCommands[typed] ?? (typed.isEmpty ? "cancelled" : "ex command")
        )
    }

    // MARK: - Normal and visual

    private mutating func readCommand(_ key: VimKey) -> Reading? {
        keys.append(display(key))

        if let pending { return resolve(pending, with: key) }
        if key.control { return readControl(key) }

        // `0` is a motion rather than a digit until a count is under way.
        if let digit = key.character.wholeNumberValue, (1...9).contains(digit) || count > 0 {
            count = count * 10 + digit
            return nil
        }

        switch key.character {
        case "\"": pending = .register; return nil
        case "r": pending = .replace; return nil
        case "m", "'", "`": pending = .mark(key.character); return nil
        case "g", "z", "Z": pending = .prefix(String(key.character), verb: nil); return nil
        case ":", "/", "?": return openCommandLine(key.character)
        default: return apply(String(key.character))
        }
    }

    /// A key with no verb waiting: a verb to hold on to, or a whole command.
    private mutating func apply(_ token: String) -> Reading? {
        if VimVocabulary.characterSearches[Character(token)] != nil {
            pending = .characterSearch(Character(token), verb: nil)
            return nil
        }
        if let verb = VimVocabulary.operators[token] {
            // In visual mode the selection is already the object, so a verb is
            // a whole command rather than the start of one.
            guard mode != .visual else {
                return complete(name: "\(verb) selection", entering: verb == "change" ? .insert : .normal)
            }
            pending = .operatorVerb(token)
            operatorCount = count
            count = 0
            return nil
        }
        if let name = VimVocabulary.commands[token] {
            return complete(name: name, entering: mode(after: token))
        }
        if let motion = VimVocabulary.motions[token] {
            return complete(name: movement(motion))
        }
        // Unknown, most likely one of the user's own mappings. Say nothing
        // rather than guess, and drop the half-command so the next key is clean.
        reset()
        return nil
    }

    private mutating func readControl(_ key: VimKey) -> Reading? {
        switch key.character {
        case "w":
            pending = .prefix("⌃w", verb: nil)
            return nil
        case "v":
            return complete(name: "visual block", entering: .visual)
        default:
            guard let name = VimVocabulary.controls[key.character] else { reset(); return nil }
            return complete(name: counted(name, count))
        }
    }

    // MARK: - Finishing something already started

    private mutating func resolve(_ pending: Pending, with key: VimKey) -> Reading? {
        switch pending {
        case .register:
            self.pending = nil
            return nil

        case .replace:
            return complete(name: "replace character with \(key.character)")

        case .mark(let kind):
            return complete(name: kind == "m" ? "set mark \(key.character)" : "jump to mark \(key.character)")

        case .characterSearch(let kind, let verb):
            let target = "\(VimVocabulary.characterSearches[kind] ?? "to") \(key.character)"
            guard let verb else { return complete(name: "move \(target)") }
            return complete(name: "\(verb) \(target)", entering: verb == "change" ? .insert : .normal)

        case .prefix(let prefix, let verb):
            return resolvePrefix(prefix, verb: verb, with: key)

        case .textObject(let verb, let inner):
            self.pending = nil
            guard let noun = VimVocabulary.textObjects[key.character] else { reset(); return nil }
            return complete(
                name: "\(verb) \(inner ? "inner" : "around") \(noun)",
                entering: verb == "change" ? .insert : .normal
            )

        case .operatorVerb(let token):
            return resolveOperator(token, with: key)
        }
    }

    private mutating func resolvePrefix(_ prefix: String, verb: String?, with key: VimKey) -> Reading? {
        pending = nil
        let token = prefix + String(key.character)

        if prefix == "⌃w" {
            guard let name = VimVocabulary.windows[key.character] else { reset(); return nil }
            return complete(name: name)
        }
        // A verb waiting on the far side of the prefix: `dgg`, `cgU`.
        if let verb {
            guard let motion = VimVocabulary.motions[token] else { reset(); return nil }
            return complete(
                name: "\(verb) \(motion.named(count: total))",
                entering: verb == "change" ? .insert : .normal
            )
        }
        if VimVocabulary.operators[token] != nil {
            pending = .operatorVerb(token)
            operatorCount = count
            count = 0
            return nil
        }
        if let name = VimVocabulary.commands[token] {
            return complete(name: name, entering: mode(after: token))
        }
        if let motion = VimVocabulary.motions[token] {
            return complete(name: movement(motion))
        }
        reset()
        return nil
    }

    private mutating func resolveOperator(_ token: String, with key: VimKey) -> Reading? {
        let verb = VimVocabulary.operators[token] ?? token

        // A count between the verb and its object: `d3w`.
        if !key.control, let digit = key.character.wholeNumberValue, (1...9).contains(digit) || count > 0 {
            count = count * 10 + digit
            return nil
        }
        // Doubling the verb acts on the line: `dd`, `yy`, `>>`, `gugu`.
        if key.character == token.last {
            pending = nil
            let lines = VimVocabulary.Motion("line", plural: "lines", move: "line")
            return complete(
                name: "\(verb) \(lines.named(count: total))",
                entering: verb == "change" ? .insert : .normal
            )
        }
        if key.character == "i" || key.character == "a" {
            pending = .textObject(verb: verb, inner: key.character == "i")
            return nil
        }
        if VimVocabulary.characterSearches[key.character] != nil {
            pending = .characterSearch(key.character, verb: verb)
            return nil
        }
        if key.character == "g" {
            pending = .prefix("g", verb: verb)
            return nil
        }

        pending = nil
        guard let motion = VimVocabulary.motions[String(key.character)] else { reset(); return nil }
        return complete(
            name: "\(verb) \(motion.named(count: total))",
            entering: verb == "change" ? .insert : .normal
        )
    }

    // MARK: - Helpers

    /// A count either side of the verb multiplies: `2d3w` is six words.
    private var total: Int {
        max(operatorCount, 1) * max(count, 1)
    }

    private func movement(_ motion: VimVocabulary.Motion) -> String {
        let verb = mode == .visual ? "extend to" : "move to"
        return counted("\(verb) \(motion.move)", count)
    }

    private func counted(_ name: String, _ count: Int) -> String {
        count > 1 ? "\(name) ×\(count)" : name
    }

    private mutating func openCommandLine(_ character: Character) -> Reading? {
        reset()
        mode = .commandLine
        opener = character
        return nil
    }

    /// `nil` where the command does not change mode, which is most of them.
    private func mode(after token: String) -> Mode? {
        switch token {
        case "i", "I", "a", "A", "o", "O", "s", "S", "C", "gi", "R": .insert
        case "v", "V", "gv": .visual
        default: mode == .visual ? .normal : nil
        }
    }

    private mutating func complete(name: String, entering next: Mode? = nil) -> Reading {
        let reading = Reading(keys: keys, name: name)
        reset()
        if let next { mode = next }
        return reading
    }

    private mutating func reset() {
        pending = nil
        keys = ""
        line = ""
        count = 0
        operatorCount = 0
    }

    /// How a key reads in the chip's key list, written the way Vim's own
    /// documentation writes it.
    private func display(_ key: VimKey) -> String {
        key.control ? "⌃\(key.character)" : String(key.character)
    }
}
