import AppKit
import Darwin

/// Spots a terminal that is waiting for a password.
///
/// A terminal window is an ordinary window as far as macOS is concerned, so
/// `sudo` asking for a password looks exactly like a shell prompt: secure input
/// stays off unless the terminal itself turns it on, which Terminal.app only
/// does when *Secure Keyboard Entry* is ticked and most others cannot do at all.
/// `MaskPolicy`'s other two signals therefore never fire, and the password is
/// typed onto the overlay a letter at a time.
///
/// So this asks the line discipline instead, which is where the answer actually
/// lives. A program collecting a password puts the terminal in **canonical mode
/// with echo off**: the kernel gathers the line, and nothing is drawn back. That
/// pair means "keys are going somewhere the screen is deliberately not showing",
/// and nothing else produces it:
///
/// - a shell at its prompt, and every full-screen program - an editor, a pager,
///   a mail client - reads a key at a time, so canonical mode is off;
/// - anything reading ordinary input leaves echo on.
///
/// `sudo`, `su`, `ssh`, `passwd`, `git`, everything built on `getpass(3)` or
/// `readpassphrase(3)`, and `read -s` in bash and zsh all land in the pair. Fish's
/// `read -s` does not: it reads raw and withholds the echo itself, which from
/// outside is indistinguishable from a full-screen program. Neither does a
/// password typed over ssh into a remote machine, where the local terminal is
/// raw and the line discipline that matters is on the other end.
@MainActor
enum PasswordPrompt {

    /// Whether a password is being asked for in the app the user is typing at.
    static func isOpenInFrontmostApp() -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
        return isOpen(inAppWith: pid)
    }

    /// Two questions, because either answer alone would be wrong.
    ///
    /// The app in front has to be running a terminal at all, or a prompt left
    /// waiting in a window behind would withhold what is typed into a browser.
    ///
    /// But once it is, *every* terminal on the machine counts, not just the ones
    /// started inside that app. Panes belonging to a multiplexer - tmux, screen,
    /// or one of the session managers - hang off a server process that is nobody's
    /// child, so a pane cannot be tied back to the window drawing it. Reading them
    /// all withholds a little more than strictly necessary, in the direction that
    /// is safe to be wrong in.
    static func isOpen(inAppWith pid: pid_t) -> Bool {
        let processes = ProcessTable.snapshot()
        guard processes.runsATerminal(under: pid) else { return false }
        return processes.terminalsInUse.contains(where: awaitsAPassword)
    }

    /// Reads one terminal's current line settings.
    static func awaitsAPassword(_ terminal: dev_t) -> Bool {
        guard let path = path(of: terminal) else { return false }
        // `O_NONBLOCK` so a terminal with nothing on the other end cannot make
        // this wait, and `O_NOCTTY` so asking about one cannot make it ours.
        let descriptor = open(path, O_RDONLY | O_NONBLOCK | O_NOCTTY)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }

        var line = termios()
        guard tcgetattr(descriptor, &line) == 0 else { return false }
        return isPasswordEntry(line.c_lflag)
    }

    /// The rule itself, kept apart from the reading of it so it can be stated in
    /// one line: the line is being assembled, and none of it is being shown.
    static func isPasswordEntry(_ localFlags: tcflag_t) -> Bool {
        localFlags & tcflag_t(ICANON) != 0 && localFlags & tcflag_t(ECHO) == 0
    }

    /// `devname` walks `/dev` looking for a match, which costs about as much as
    /// everything else here put together. Device numbers are handed out for the
    /// life of the terminal and never reused while it exists, so the answer is
    /// kept rather than asked again for every key.
    private static var paths: [dev_t: String] = [:]

    private static func path(of terminal: dev_t) -> String? {
        if let known = paths[terminal] { return known }
        guard let name = devname(terminal, S_IFCHR) else { return nil }
        let path = "/dev/" + String(cString: name)
        paths[terminal] = path
        return path
    }
}

/// Every process on the machine, read in one call.
///
/// Read through `sysctl` rather than the friendlier `proc_pidinfo`, which
/// refuses to describe processes owned by anyone else: `sudo` is setuid root the
/// moment it starts, so the one process this is looking for is exactly the one
/// that would be missing.
struct ProcessTable {

    struct Process {
        let id: pid_t
        let parent: pid_t
        /// The terminal this process reads from, or `nil` for the great majority
        /// that have none.
        let terminal: dev_t?
    }

    let processes: [Process]

    static func snapshot() -> ProcessTable {
        ProcessTable(processes: read().map {
            Process(
                id: $0.kp_proc.p_pid,
                parent: $0.kp_eproc.e_ppid,
                // `NODEV`, the "no terminal" device number, is a macro rather
                // than a constant, so it does not survive the import.
                terminal: $0.kp_eproc.e_tdev == -1 ? nil : $0.kp_eproc.e_tdev
            )
        })
    }

    /// The terminals that something is still running on.
    ///
    /// Liveness is the point of going through the process table at all. A
    /// terminal device outlives the session that used it and keeps the settings
    /// it was last left in, so one abandoned at a password prompt - a `sudo`
    /// killed rather than answered - would otherwise read as a prompt forever.
    var terminalsInUse: Set<dev_t> {
        Set(processes.compactMap(\.terminal))
    }

    /// Whether `root` or anything it started is attached to a terminal.
    ///
    /// This is what makes an app a terminal, without keeping a list of which
    /// apps those are: a terminal is a window with a shell running in it. It
    /// holds for the ones with a helper process in between - an editor's built-in
    /// terminal, a multiplexer's client - because the shell is still somewhere
    /// underneath.
    func runsATerminal(under root: pid_t) -> Bool {
        var children: [pid_t: [pid_t]] = [:]
        var terminals: Set<pid_t> = []
        for process in processes {
            children[process.parent, default: []].append(process.id)
            if process.terminal != nil { terminals.insert(process.id) }
        }

        // The seen set is not an optimisation: a process reparented while the
        // table was being read can describe a loop, and this walk would not end.
        var pending = [root]
        var seen: Set<pid_t> = [root]
        while let pid = pending.popLast() {
            if terminals.contains(pid) { return true }
            for child in children[pid] ?? [] where seen.insert(child).inserted {
                pending.append(child)
            }
        }
        return false
    }

    private static func read() -> [kinfo_proc] {
        var request: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        // Twice at most: processes start and exit between the table being
        // measured and being read, and the second measurement covers the ones
        // that arrived during the first.
        for _ in 0..<2 {
            var size = 0
            guard sysctl(&request, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }

            let capacity = size / MemoryLayout<kinfo_proc>.stride + 16
            var table = [kinfo_proc](repeating: kinfo_proc(), count: capacity)
            size = capacity * MemoryLayout<kinfo_proc>.stride

            if sysctl(&request, 4, &table, &size, nil, 0) == 0 {
                return Array(table.prefix(size / MemoryLayout<kinfo_proc>.stride))
            }
        }
        return []
    }
}
