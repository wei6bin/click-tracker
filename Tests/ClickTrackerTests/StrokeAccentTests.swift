import XCTest
@testable import ClickTracker

final class StrokeAccentTests: XCTestCase {

    private func accent(_ label: String, modifierOnly: Bool = false) -> StrokeAccent {
        StrokeAccent(label: label, isModifierOnly: modifierOnly)
    }

    func testAPlainKeyIsLight() {
        XCTAssertEqual(accent("a"), .light)
        XCTAssertEqual(accent("7"), .light)
        XCTAssertEqual(accent("␣"), .light)
    }

    func testAClickOpensARing() {
        XCTAssertEqual(accent(KeyNamer.Mouse.left.symbol), .click)
        XCTAssertEqual(accent(KeyNamer.Mouse.right.symbol), .click)
    }

    /// A ⌘-click is one action, and the action is the click. It opens a ring
    /// rather than landing as a shortcut.
    func testAModifiedClickStillOpensARing() {
        XCTAssertEqual(accent("⌘" + KeyNamer.Mouse.left.symbol), .click)
        XCTAssertEqual(accent("⌃⇧" + KeyNamer.Mouse.right.symbol), .click)
    }

    func testAModifierIsHeavy() {
        XCTAssertEqual(accent("⇧", modifierOnly: true), .heavy)
        XCTAssertEqual(accent("⇪", modifierOnly: true), .heavy)
        XCTAssertEqual(accent("fn", modifierOnly: true), .heavy)
    }

    func testAShortcutIsHeavy() {
        XCTAssertEqual(accent("⌘S"), .heavy)
        XCTAssertEqual(accent("⌃⌥⇧⌘K"), .heavy)
    }

    func testDeleteErases() {
        XCTAssertEqual(accent("⌫"), .erase)
        XCTAssertEqual(accent("⌦"), .erase)
    }

    /// A delete with a modifier held is still a delete: it is the one being
    /// pressed that decides which way the panel moves.
    func testAModifiedDeleteStillErases() {
        XCTAssertEqual(accent("⌥⌫"), .erase)
        XCTAssertEqual(accent("⌘⌫"), .erase)
    }

    /// The property the masking depends on. A withheld key arrives as a bare
    /// `x` with its key code and modifiers already stripped, so it has to
    /// classify exactly the way a typed `x` does - anything else would put the
    /// shape of a password back on screen in the animation after the masking
    /// had just taken it off the chips.
    func testAWithheldKeyIsIndistinguishableFromATypedOne() {
        let withheld = accent(KeyNamer.Masked.identity.symbol)

        XCTAssertEqual(withheld, .light)
        XCTAssertEqual(withheld, accent("x"))
    }

    /// The panel gives when it is struck and is pulled up when something is
    /// eaten, so the two must not share a sign.
    func testTheEraseKickOpposesTheOthers() {
        XCTAssertGreaterThan(StrokeAccent.heavy.jostle, StrokeAccent.light.jostle)
        XCTAssertGreaterThan(StrokeAccent.light.jostle, 0)
        XCTAssertGreaterThan(StrokeAccent.click.jostle, 0)
        XCTAssertLessThan(StrokeAccent.erase.jostle, 0)
    }

    /// The click glyphs have to be glyphs, not words - a word among `⌘`, `⇧`
    /// and `⏎` reads as something having gone wrong, which is what they were
    /// changed away from.
    func testTheClickGlyphsAreSingleCharacters() {
        XCTAssertEqual(KeyNamer.Mouse.left.symbol.count, 1)
        XCTAssertEqual(KeyNamer.Mouse.right.symbol.count, 1)
        XCTAssertNotEqual(KeyNamer.Mouse.left.symbol, KeyNamer.Mouse.right.symbol)
    }

    /// The spelled-out names are what the statistics window and the CSV read
    /// from, and a glyph is no use in either.
    func testTheClickNamesStaySpelledOut() {
        XCTAssertEqual(KeyNamer.Mouse.left.name, "Left Click")
        XCTAssertEqual(KeyNamer.Mouse.right.name, "Right Click")
        XCTAssertFalse(KeyNamer.Mouse.left.isSelfDescribing)
    }
}
