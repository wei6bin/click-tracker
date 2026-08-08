import XCTest
@testable import ClickTracker

final class VimReaderTests: XCTestCase {

    private var reader = VimReader()

    override func setUp() {
        super.setUp()
        reader = VimReader()
    }

    /// Types a run of keys and returns the last thing that was named, which is
    /// what the panel would show. `⌃` prefixes a control key.
    @discardableResult
    private func type(_ keys: String) -> VimReader.Reading? {
        var last: VimReader.Reading?
        var control = false
        for character in keys {
            if character == "⌃" { control = true; continue }
            if let reading = reader.read(VimKey(character: character, control: control)) { last = reading }
            control = false
        }
        return last
    }

    private func name(_ keys: String) -> String? { type(keys)?.name }

    /// A command read on its own, from a fresh normal mode. Needed wherever one
    /// assertion would otherwise leave the reader somewhere the next one does
    /// not expect - `ciw` ends in insert mode, and everything after it is text.
    private func alone(_ keys: String) -> String? {
        reader = VimReader()
        return name(keys)
    }

    // MARK: - Nothing is said until a command is finished

    /// The heart of it. `d` is not a command, it is a verb waiting for an
    /// object, and naming it early would be naming something that never happened.
    func testAVerbAloneSaysNothing() {
        XCTAssertNil(reader.read(VimKey(character: "d")))
    }

    func testACommandIsNamedOnTheKeyThatFinishesIt() {
        XCTAssertNil(reader.read(VimKey(character: "c")))
        XCTAssertNil(reader.read(VimKey(character: "i")))
        XCTAssertEqual(reader.read(VimKey(character: "w"))?.name, "change inner word")
    }

    func testTheKeysOfTheCommandComeBackWithIt() {
        XCTAssertEqual(type("ciw")?.keys, "ciw")
    }

    // MARK: - Operators

    func testDoublingAVerbActsOnTheLine() {
        XCTAssertEqual(name("dd"), "delete line")
        XCTAssertEqual(name("yy"), "yank line")
        XCTAssertEqual(name(">>"), "indent line")
    }

    func testAVerbWithAMotion() {
        XCTAssertEqual(name("dw"), "delete word")
        XCTAssertEqual(name("d$"), "delete to end of line")
        XCTAssertEqual(name("y}"), "yank paragraph")
    }

    func testAVerbWithATextObject() {
        XCTAssertEqual(alone("ciw"), "change inner word")
        XCTAssertEqual(alone("dap"), "delete around paragraph")
        XCTAssertEqual(alone("ci\""), "change inner quotes")
        XCTAssertEqual(alone("da("), "delete around parentheses")
    }

    func testAVerbWithACharacterSearch() {
        XCTAssertEqual(name("dt,"), "delete before ,")
        XCTAssertEqual(name("cf)"), "change to )")
    }

    /// A verb has to survive whatever comes between it and its object, and `g`
    /// is the case that would otherwise lose it.
    func testAVerbSurvivesAPrefixedMotion() {
        XCTAssertEqual(name("dgg"), "delete to first line")
    }

    func testTheGFormsOfAVerb() {
        XCTAssertEqual(name("guiw"), "lowercase inner word")
        XCTAssertEqual(name("gUU"), "uppercase line")
    }

    // MARK: - Counts

    func testACountBeforeTheVerb() {
        XCTAssertEqual(name("3dd"), "delete 3 lines")
    }

    func testACountBetweenTheVerbAndTheMotion() {
        XCTAssertEqual(name("d3w"), "delete 3 words")
    }

    /// A count either side multiplies rather than replacing: `2d3w` is six.
    func testCountsEitherSideMultiply() {
        XCTAssertEqual(name("2d3w"), "delete 6 words")
    }

    func testACountOnAMovement() {
        XCTAssertEqual(name("5j"), "move to down ×5")
    }

    /// `0` is the start of the line until a count is already under way, and a
    /// digit after that. Getting this backwards would make `10j` mean nothing.
    func testZeroIsAMotionUntilACountHasBegun() {
        XCTAssertEqual(name("0"), "move to start of line")
        reader = VimReader()
        XCTAssertEqual(name("10j"), "move to down ×10")
    }

    // MARK: - Modes

    func testInsertingStopsNamingKeys() {
        XCTAssertEqual(name("i"), "insert")
        // Everything after this is text, not commands.
        XCTAssertNil(name("dd"))
    }

    func testEscapeComesBackToNormal() {
        type("i")
        XCTAssertEqual(name("\u{1B}"), "normal mode")
        XCTAssertEqual(name("dd"), "delete line")
    }

    /// Control-[ is escape, and is what a good many people actually press.
    func testControlBracketIsAlsoEscape() {
        type("i")
        type("⌃[")
        XCTAssertEqual(name("x"), "delete character")
    }

    func testChangingLeavesYouInInsertMode() {
        XCTAssertEqual(name("ciw"), "change inner word")
        XCTAssertNil(name("dd"))
    }

    func testDeletingDoesNotLeaveYouInInsertMode() {
        XCTAssertEqual(name("diw"), "delete inner word")
        XCTAssertEqual(name("dd"), "delete line")
    }

    /// In visual mode the selection is already the object, so a verb is a whole
    /// command rather than the start of one.
    func testAVerbInVisualModeActsOnTheSelection() {
        XCTAssertEqual(name("v"), "visual")
        XCTAssertEqual(name("d"), "delete selection")
        // And that put us back in normal mode.
        XCTAssertEqual(name("dd"), "delete line")
    }

    func testMotionsInVisualModeExtendTheSelection() {
        type("v")
        XCTAssertEqual(name("w"), "extend to next word")
    }

    // MARK: - The command line

    func testAnExCommandIsNamedWhenItIsRun() {
        XCTAssertNil(name(":w"))
        XCTAssertEqual(name("\r"), "write")
    }

    func testAnUnknownExCommandIsNotGuessedAt() {
        XCTAssertEqual(name(":Telescope\r"), "ex command")
    }

    func testASearchIsNamedWithWhatWasSearchedFor() {
        XCTAssertEqual(name("/needle\r"), "search for needle")
    }

    func testEscapingTheCommandLineNamesNoCommand() {
        type(":wq")
        XCTAssertEqual(name("\u{1B}"), "normal mode")
        XCTAssertEqual(name("dd"), "delete line")
    }

    // MARK: - Control keys and windows

    func testControlKeys() {
        XCTAssertEqual(name("⌃r"), "redo")
        XCTAssertEqual(name("⌃d"), "half page down")
    }

    func testWindowCommands() {
        XCTAssertEqual(name("⌃wv"), "split window vertically")
        XCTAssertEqual(name("⌃wl"), "window right")
    }

    func testControlVEntersVisualBlock() {
        XCTAssertEqual(name("⌃v"), "visual block")
        XCTAssertEqual(name("d"), "delete selection")
    }

    // MARK: - Keys that take an argument

    func testReplaceTakesTheCharacterAfterIt() {
        XCTAssertEqual(name("rx"), "replace character with x")
    }

    func testMarksAreSetAndJumpedTo() {
        XCTAssertEqual(name("ma"), "set mark a")
        XCTAssertEqual(name("'a"), "jump to mark a")
    }

    /// A register is a modifier on the command that follows, not a command.
    func testARegisterIsNotACommandOfItsOwn() {
        XCTAssertNil(name("\"a"))
        XCTAssertEqual(name("yy"), "yank line")
    }

    // MARK: - Not guessing

    /// A user's own mappings cannot be known from outside, and a wrong name is
    /// worse than none. `<leader>ff` is somebody's file finder and this has no
    /// business claiming otherwise.
    func testAnUnknownKeySaysNothing() {
        XCTAssertNil(name("Q"))
    }

    /// And having said nothing, it must not leave a half-command behind that
    /// swallows the next real one.
    func testAnUnknownKeyDoesNotPoisonWhatComesNext() {
        type("Q")
        XCTAssertEqual(name("dd"), "delete line")
    }

    func testAnUnknownObjectAfterAVerbIsNotGuessedAt() {
        XCTAssertNil(name("diq"))
        XCTAssertEqual(name("dd"), "delete line")
    }

    /// Losing focus means the keys in between went somewhere this never saw, so
    /// whatever was half-typed can no longer be trusted.
    func testResyncClearsAHalfTypedCommand() {
        type("2d")
        reader.resync()
        XCTAssertEqual(name("dd"), "delete line")
    }
}
