import XCTest
@testable import ClickTracker

/// Reads the machine's real keyboard layout, so these are deliberately written
/// to hold on any Latin layout rather than to assume US ANSI.
@MainActor
final class KeyLayoutTests: XCTestCase {

    private let layout = KeyLayout.shared

    /// Whatever a letter key types unmodified, it is one character and it is
    /// not a capital - which is the property the chord matching leans on now
    /// that it no longer folds case itself.
    func testALetterKeyTypesOneLowercaseCharacter() {
        guard let typed = layout.unshiftedCharacter(forKeyCode: 1) else {
            return XCTFail("no layout data - the machine has no keyboard layout?")
        }

        XCTAssertEqual(typed.count, 1)
        XCTAssertEqual(typed, typed.lowercased())
    }

    /// It is asked once per key press, so a wrong answer the second time would
    /// show up as shortcuts that name themselves only occasionally.
    func testTheAnswerIsStable() {
        XCTAssertEqual(
            layout.unshiftedCharacter(forKeyCode: 1),
            layout.unshiftedCharacter(forKeyCode: 1)
        )
    }

    /// Arrows carry no character to match on. Whatever comes back must not be
    /// something a menu could describe as a character, or an arrow shortcut
    /// would be looked up under a codepoint no menu ever uses.
    func testAnArrowHasNoCharacterWorthMatching() {
        let typed = layout.unshiftedCharacter(forKeyCode: 123)

        XCTAssertEqual(Chord.trigger(for: typed, keyCode: 123), .virtualKey(123))
    }
}
