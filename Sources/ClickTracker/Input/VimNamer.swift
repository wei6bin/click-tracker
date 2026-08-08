import AppKit

/// Names Vim commands in the apps the user has said are Vim apps.
///
/// Which apps, rather than detecting Vim, and deliberately so. Neovim in a
/// terminal is not a process you can reliably find from outside - it may be
/// under tmux, under a session manager, over ssh, or three tabs away from the
/// one on screen - and vim bindings are not Neovim's anyway: the same keys are
/// in VS Code, Zed, IntelliJ and the terminal's own reader. A list of apps is
/// both simpler and right more often than a guess.
///
/// One reader per app, kept between visits, because Vim's mode is a property of
/// the editor rather than of this app: switching to a browser and back does not
/// leave insert mode. Focus changes do force a resync, though - keys pressed
/// while another app had focus were never seen, so whatever is half-typed here
/// can no longer be trusted.
@MainActor
final class VimNamer {

    /// Called with the id of the chip to name, and what the command it
    /// completed does. The name lands on the last key of the command, which is
    /// the one that finished it - `ciw` reads as three chips with "change inner
    /// word" under the `w`.
    var onResolve: ((Int, String) -> Void)?

    private let settings: AppSettings
    private var readers: [String: VimReader] = [:]
    private var lastApp: String?

    init(settings: AppSettings) {
        self.settings = settings
    }

    /// Whether this press should be read as Vim rather than looked up in a menu.
    func handles(_ stroke: Keystroke) -> Bool {
        guard !settings.vimBundleIDs.isEmpty, let bundleID = AppIdentity.frontmost?.bundleID else { return false }
        guard settings.vimBundleIDs.contains(bundleID) else { return false }
        // Command and option belong to the app around the editor - `⌘T` opens a
        // terminal tab, it does not mean anything to Vim.
        guard let chord = stroke.chord, !chord.command, !chord.option else { return false }
        return true
    }

    func read(_ stroke: Keystroke, id: Int) {
        guard let bundleID = AppIdentity.frontmost?.bundleID, let key = key(for: stroke) else { return }

        if lastApp != bundleID {
            // Whatever was half-typed here happened before the user left, and
            // the keys since then went somewhere this never saw.
            readers[bundleID]?.resync()
            lastApp = bundleID
        }

        var reader = readers[bundleID] ?? VimReader()
        let reading = reader.read(key)
        readers[bundleID] = reader

        guard let reading else { return }
        onResolve?(id, reading.name)
    }

    func forget() {
        readers.removeAll()
        lastApp = nil
    }

    /// The press as Vim would see it: one character, and whether control was
    /// held. Anything with no character - an arrow, a function key - is not
    /// part of Vim's language and is left alone.
    private func key(for stroke: Keystroke) -> VimKey? {
        guard let typed = stroke.typed, let character = typed.first, typed.count == 1 else {
            return escapeOrReturn(stroke)
        }
        return VimKey(character: character, control: stroke.chord?.control ?? false)
    }

    /// Escape and return carry no ordinary character but are both part of the
    /// language: one ends every command, the other runs the command line.
    private func escapeOrReturn(_ stroke: Keystroke) -> VimKey? {
        switch stroke.keyCode {
        case KeyNamer.escapeKeyCode: VimKey(character: "\u{1B}")
        case KeyNamer.returnKeyCode, KeyNamer.enterKeyCode: VimKey(character: "\r")
        default: nil
        }
    }
}
