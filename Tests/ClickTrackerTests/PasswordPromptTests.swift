import Darwin
import XCTest
@testable import ClickTracker

@MainActor
final class PasswordPromptTests: XCTestCase {

    // MARK: - The rule

    /// The line is being assembled by the kernel, and none of it is coming back
    /// to the screen: `sudo`, `ssh` and every other `getpass` caller.
    func testCanonicalWithoutEchoIsAPrompt() {
        XCTAssertTrue(PasswordPrompt.isPasswordEntry(tcflag_t(ICANON | ISIG)))
    }

    /// A shell at its prompt and every full-screen program read a key at a time
    /// and draw their own screen. Echo is off there too, which is exactly why
    /// echo alone cannot be the test.
    func testRawWithoutEchoIsAFullScreenProgram() {
        XCTAssertFalse(PasswordPrompt.isPasswordEntry(tcflag_t(ISIG)))
    }

    func testCanonicalWithEchoIsOrdinaryTyping() {
        XCTAssertFalse(PasswordPrompt.isPasswordEntry(tcflag_t(ICANON | ECHO | ISIG)))
    }

    // MARK: - Reading a real terminal

    /// Drives the whole read - device number to `/dev` entry to line settings -
    /// against a terminal put into the state `sudo` puts one in.
    func testAPromptOnARealTerminalIsSeen() throws {
        let terminal = try Terminal()

        terminal.set { $0.c_lflag |= tcflag_t(ICANON); $0.c_lflag &= ~tcflag_t(ECHO) }

        XCTAssertTrue(PasswordPrompt.awaitsAPassword(terminal.device))
    }

    func testATerminalEchoingWhatIsTypedIsNotAPrompt() throws {
        let terminal = try Terminal()

        terminal.set { $0.c_lflag |= tcflag_t(ICANON | ECHO) }

        XCTAssertFalse(PasswordPrompt.awaitsAPassword(terminal.device))
    }

    /// The settings are read afresh, not remembered from the first look: a
    /// prompt opens and closes inside the life of one terminal.
    func testTheAnswerFollowsTheTerminal() throws {
        let terminal = try Terminal()

        terminal.set { $0.c_lflag |= tcflag_t(ICANON | ECHO) }
        XCTAssertFalse(PasswordPrompt.awaitsAPassword(terminal.device))

        terminal.set { $0.c_lflag &= ~tcflag_t(ECHO) }
        XCTAssertTrue(PasswordPrompt.awaitsAPassword(terminal.device))

        terminal.set { $0.c_lflag |= tcflag_t(ECHO) }
        XCTAssertFalse(PasswordPrompt.awaitsAPassword(terminal.device))
    }

    func testADeviceThatIsNotATerminalIsNotAPrompt() {
        XCTAssertFalse(PasswordPrompt.awaitsAPassword(-1))
    }

    // MARK: - Which terminals count

    func testTerminalsInUseAreTheOnesSomethingIsRunningOn() {
        let table = ProcessTable(processes: [
            .init(id: 1, parent: 0, terminal: nil),
            .init(id: 10, parent: 1, terminal: 16),
            .init(id: 11, parent: 10, terminal: 16),
            .init(id: 12, parent: 1, terminal: 17),
        ])

        XCTAssertEqual(table.terminalsInUse, [16, 17])
    }

    /// A terminal device keeps the settings it was last left in after the
    /// session using it has gone, so an abandoned prompt would read as a live
    /// one forever if the process table were not the source of the list.
    func testATerminalNothingIsRunningOnIsNotInUse() {
        let table = ProcessTable(processes: [.init(id: 1, parent: 0, terminal: nil)])

        XCTAssertTrue(table.terminalsInUse.isEmpty)
    }

    // MARK: - Which apps are terminals

    func testAnAppWithAShellUnderItRunsATerminal() {
        let table = ProcessTable(processes: [
            .init(id: 500, parent: 1, terminal: nil),   // the window
            .init(id: 501, parent: 500, terminal: 16),  // the shell in it
        ])

        XCTAssertTrue(table.runsATerminal(under: 500))
    }

    /// The shell is often not the app's own child: an editor starts one through
    /// a helper process, and a multiplexer's client is a level down again.
    func testAShellFurtherDownStillCounts() {
        let table = ProcessTable(processes: [
            .init(id: 500, parent: 1, terminal: nil),
            .init(id: 501, parent: 500, terminal: nil),
            .init(id: 502, parent: 501, terminal: 16),
        ])

        XCTAssertTrue(table.runsATerminal(under: 500))
    }

    func testAnAppWithNoTerminalUnderItDoesNot() {
        let table = ProcessTable(processes: [
            .init(id: 500, parent: 1, terminal: nil),
            .init(id: 501, parent: 500, terminal: nil),
            .init(id: 600, parent: 1, terminal: 16),   // someone else's terminal
        ])

        XCTAssertFalse(table.runsATerminal(under: 500))
    }

    /// A process reparented while the table was being read can leave a cycle in
    /// it. The walk has to end anyway.
    func testALoopInTheTableDoesNotHang() {
        let table = ProcessTable(processes: [
            .init(id: 500, parent: 501, terminal: nil),
            .init(id: 501, parent: 500, terminal: nil),
        ])

        XCTAssertFalse(table.runsATerminal(under: 500))
    }

    // MARK: - The machine's own terminals

    /// The snapshot is a read of the live machine, so the one thing it can be
    /// held to is that it describes this process correctly.
    func testTheSnapshotDescribesThisProcess() {
        let table = ProcessTable.snapshot()

        let me = table.processes.first { $0.id == getpid() }
        XCTAssertNotNil(me)
        XCTAssertEqual(me?.parent, getppid())
    }

    /// A terminal with nothing running on it is not in use, however freshly it
    /// was made: the liveness rule seen from the other side.
    func testATerminalWithNothingRunningOnItIsNotInUse() throws {
        let terminal = try Terminal()

        XCTAssertFalse(ProcessTable.snapshot().terminalsInUse.contains(terminal.device))
    }
}

/// A terminal of the test's own, to put into whichever state is being asked
/// about. The pair is closed when the test that made it ends.
private final class Terminal {

    let device: dev_t

    private var controller: Int32 = -1
    private var terminal: Int32 = -1

    init() throws {
        guard openpty(&controller, &terminal, nil, nil, nil) == 0 else {
            throw XCTSkip("no pseudo-terminal available")
        }
        var attributes = stat()
        guard fstat(terminal, &attributes) == 0 else { throw XCTSkip("cannot describe the terminal") }
        device = attributes.st_rdev
    }

    func set(_ change: (inout termios) -> Void) {
        var line = termios()
        tcgetattr(terminal, &line)
        change(&line)
        tcsetattr(terminal, TCSANOW, &line)
    }

    deinit {
        close(terminal)
        close(controller)
    }
}
