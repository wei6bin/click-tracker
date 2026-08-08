import XCTest
@testable import ClickTracker

final class ChordTests: XCTestCase {

    // MARK: - What a menu says

    /// Command is the odd one out. Every other modifier is present when its bit
    /// is set; command is present unless bit 3 is. A menu item with no bits at
    /// all is `⌘S`, not a bare `S`, and reading that backwards would match every
    /// shortcut to the wrong thing rather than to nothing - which is far worse,
    /// because it would look like it was working.
    func testAMenuWithNoModifierBitsStillMeansCommand() {
        let chord = Chord(character: "s", menuModifiers: 0)

        XCTAssertTrue(chord.command)
        XCTAssertFalse(chord.shift)
        XCTAssertFalse(chord.option)
        XCTAssertFalse(chord.control)
    }

    func testTheNoCommandBitTakesCommandAway() {
        XCTAssertFalse(Chord(character: "s", menuModifiers: 8).command)
    }

    func testEachOtherBitAddsItsModifier() {
        XCTAssertTrue(Chord(character: "s", menuModifiers: 1).shift)
        XCTAssertTrue(Chord(character: "s", menuModifiers: 2).option)
        XCTAssertTrue(Chord(character: "s", menuModifiers: 4).control)
    }

    func testBitsCombine() {
        // Shift and option, with command still implied.
        let chord = Chord(character: "s", menuModifiers: 1 | 2)

        XCTAssertTrue(chord.command)
        XCTAssertTrue(chord.shift)
        XCTAssertTrue(chord.option)
        XCTAssertFalse(chord.control)
    }

    /// A control-only shortcut: no command, control set.
    func testAControlOnlyShortcutHasNoCommand() {
        let chord = Chord(character: "a", menuModifiers: 4 | 8)

        XCTAssertFalse(chord.command)
        XCTAssertTrue(chord.control)
    }

    // MARK: - What a press says

    private func press(_ characters: String?, keyCode: UInt16 = 1, command: Bool = false, shift: Bool = false, option: Bool = false, control: Bool = false) -> Chord {
        Chord(characters: characters, keyCode: keyCode, command: command, shift: shift, option: option, control: control)
    }

    /// The whole point: a press and the menu entry for it have to come out
    /// equal, or nothing is ever named.
    func testAPressMatchesTheMenuEntryForIt() {
        XCTAssertEqual(press("s", command: true), Chord(character: "s", menuModifiers: 0))
    }

    /// Shift is carried as a flag, so it must not also be carried in the
    /// character. `⇧⌘S` types a capital `S` while the menu offers `s`, and
    /// comparing those as-is would break every shortcut with a shift in it.
    func testShiftIsNotCountedTwice() {
        XCTAssertEqual(press("S", command: true, shift: true), Chord(character: "s", menuModifiers: 1))
    }

    func testACapitalInTheMenuIsFoldedTheSameWay() {
        XCTAssertEqual(Chord(character: "S", menuModifiers: 1), Chord(character: "s", menuModifiers: 1))
    }

    func testDifferentModifiersAreDifferentChords() {
        XCTAssertNotEqual(press("s", command: true), press("s", command: true, shift: true))
        XCTAssertNotEqual(press("s", command: true), press("s", control: true))
    }

    // MARK: - Keys with no character

    /// Arrows and function keys do come back as characters, but as codepoints in
    /// a private-use block that means nothing to a menu. Matching on those would
    /// work right until the menu described the same key by its position.
    func testAnArrowIsMatchedByItsPlaceNotItsCodepoint() {
        // NSLeftArrowFunctionKey, key code 123.
        XCTAssertEqual(press("\u{F702}", keyCode: 123, command: true).trigger, .virtualKey(123))
    }

    func testAnArrowPressMatchesAnArrowMenuEntry() {
        XCTAssertEqual(press("\u{F702}", keyCode: 123, command: true), Chord(virtualKey: 123, menuModifiers: 0))
    }

    /// A menu describes return, tab and delete with control characters. Those
    /// are not characters worth matching on either.
    func testAControlCharacterFallsBackToThePlace() {
        XCTAssertEqual(Chord.trigger(for: "\u{8}", keyCode: 51), .virtualKey(51))
        XCTAssertEqual(Chord.trigger(for: "\u{D}", keyCode: 36), .virtualKey(36))
    }

    func testNoCharacterAtAllFallsBackToThePlace() {
        XCTAssertEqual(Chord.trigger(for: nil, keyCode: 49), .virtualKey(49))
        XCTAssertEqual(Chord.trigger(for: "", keyCode: 49), .virtualKey(49))
    }

    /// Space is printable, and is a real shortcut character (`⌃Space`).
    func testSpaceIsARealCharacter() {
        XCTAssertEqual(Chord.trigger(for: " ", keyCode: 49), .character(" "))
    }

    // MARK: - Shift and punctuation

    /// The case that folding case could never fix. A menu describes Zoom In as
    /// `.` with a shift bit; the press that invokes it types `>`. Feeding the
    /// chord the key's unmodified character is what makes the two meet, and
    /// without it every punctuation shortcut silently goes unnamed.
    func testAShiftedPunctuationPressMatchesItsMenuEntry() {
        // Key code 47 is the full stop; `.` is what it types with nothing held.
        let pressed = press(".", keyCode: 47, command: true, shift: true)

        XCTAssertEqual(pressed, Chord(character: ".", menuModifiers: 1))
    }

    func testTheShiftedAndUnshiftedFormsOfAKeyAreNotConfused() {
        XCTAssertNotEqual(
            press(".", keyCode: 47, command: true, shift: true),
            press(".", keyCode: 47, command: true)
        )
    }

    // MARK: - What counts as a shortcut

    /// Shift alone is a capital letter, not a command, and nothing in a menu
    /// would match it anyway.
    func testShiftAloneIsNotAShortcut() {
        XCTAssertFalse(press("A", shift: true).isShortcut)
        XCTAssertFalse(press("a").isShortcut)
    }

    func testAnyOfTheOtherThreeMakesItAShortcut() {
        XCTAssertTrue(press("a", command: true).isShortcut)
        XCTAssertTrue(press("a", option: true).isShortcut)
        XCTAssertTrue(press("a", control: true).isShortcut)
    }
}
