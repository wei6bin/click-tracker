import AppKit

/// Turns `⇧⌘S` into `Save As…`.
///
/// The chord tells an audience which keys moved. The name tells them what you
/// did, which is the thing they were actually trying to follow.
///
/// Reading another app's menus is slow enough that it cannot happen before the
/// chip is shown, so it does not try to. The chip lands saying `⇧⌘S`, the
/// lookup runs off the main thread, and the name arrives a beat later and is
/// added to the chip that is already on screen. A shortcut that resolves to
/// nothing simply stays as it was, which is what the app did before this
/// existed.
@MainActor
final class ShortcutResolver {

    /// How long an app's menus are trusted for.
    ///
    /// Short, because titles are contextual: `Undo Typing` becomes `Undo Paste`
    /// as you work, and a name that is confidently out of date is worse than no
    /// name. Long enough that a burst of shortcuts costs one scan.
    private static let freshness: TimeInterval = 8

    /// Called with the id of the chip to add a name to, and the name.
    var onResolve: ((Int, String) -> Void)?

    private let settings: AppSettings
    private var cache: [pid_t: (index: ShortcutIndex, builtAt: Date)] = [:]
    /// Apps currently being scanned, so a run of shortcuts in one app does not
    /// start a scan per press.
    private var scanning: Set<pid_t> = []
    /// Chips waiting on the scan of the app they were pressed in.
    private var waiting: [pid_t: [(id: Int, chord: Chord)]] = [:]

    init(settings: AppSettings) {
        self.settings = settings
    }

    /// Asks what the press that produced chip `id` is called, if it is the kind
    /// of press that has a name.
    func resolve(_ stroke: Keystroke, id: Int) {
        guard settings.namesShortcuts else { return }
        // Shift alone is a capital letter, not a command. Nothing else in the
        // menus would match it anyway, so this only saves the work.
        guard let chord = stroke.chord, chord.isShortcut else { return }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }

        if let cached = cache[pid], Date().timeIntervalSince(cached.builtAt) < Self.freshness {
            deliver(cached.index, to: [(id, chord)])
            return
        }

        waiting[pid, default: []].append((id, chord))
        scan(pid)
    }

    func forget() {
        cache.removeAll()
        waiting.removeAll()
    }

    private func scan(_ pid: pid_t) {
        guard !scanning.contains(pid) else { return }
        scanning.insert(pid)

        Task { [weak self] in
            // Off the main thread: every attribute read is a round trip to
            // another process, and a wedged app must not take the overlay with
            // it.
            let index = await Task.detached(priority: .utility) {
                MenuBarScanner.index(forProcess: pid)
            }.value

            guard let self else { return }
            scanning.remove(pid)
            cache[pid] = (index, Date())

            let pending = waiting.removeValue(forKey: pid) ?? []
            deliver(index, to: pending)
        }
    }

    private func deliver(_ index: ShortcutIndex, to pending: [(id: Int, chord: Chord)]) {
        for entry in pending {
            guard let action = index.action(for: entry.chord) else { continue }
            onResolve?(entry.id, action)
        }
    }
}
