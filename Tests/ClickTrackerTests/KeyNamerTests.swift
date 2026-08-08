import AppKit
import XCTest
@testable import ClickTracker

final class KeyNamerTests: XCTestCase {

    private let aKeyCode: UInt16 = 0

    private func display(_ characters: String?, _ flags: NSEvent.ModifierFlags = [], keyCode: UInt16? = nil) -> String {
        KeyNamer.displaySymbol(keyCode: keyCode ?? aKeyCode, characters: characters, flags: flags)
    }

    // MARK: - What the overlay draws

    func testLettersAreShownAsTyped() {
        XCTAssertEqual(display("a"), "a")
        XCTAssertEqual(display("z"), "z")
    }

    func testShiftedLettersAreShownCapitalised() {
        // `charactersIgnoringModifiers` already applies shift.
        XCTAssertEqual(display("A", .shift), "A")
    }

    /// Caps lock is documented as ignored by `charactersIgnoringModifiers`, so
    /// the case has to be restated - otherwise a locked keyboard reports `a` for
    /// a key that just typed a capital.
    func testCapsLockShowsCapitals() {
        XCTAssertEqual(display("a", .capsLock), "A")
        XCTAssertEqual(display("A", .capsLock), "A", "already-capitalised input must survive unchanged")
    }

    func testCapsLockWithShiftShowsLowercase() {
        XCTAssertEqual(display("A", [.capsLock, .shift]), "a")
        XCTAssertEqual(display("a", [.capsLock, .shift]), "a")
    }

    func testCapsLockLeavesNonLettersAlone() {
        XCTAssertEqual(display("2", .capsLock), "2")
        XCTAssertEqual(display("@", [.capsLock, .shift]), "@")
    }

    func testNamedKeysIgnoreWhateverTheyProduce() {
        XCTAssertEqual(display("\r", keyCode: 36), "⏎")
        XCTAssertEqual(display(" ", keyCode: 49), "␣")
    }

    func testUnprintableCharactersFallBackToTheKeyCode() {
        XCTAssertEqual(display("\u{1B}", keyCode: 200), "Key 200")
        XCTAssertEqual(display(nil, keyCode: 200), "Key 200")
        XCTAssertEqual(display("", keyCode: 200), "Key 200")
    }

    // MARK: - What the tally counts

    /// One physical key is one row in the statistics, however it was shifted.
    func testCountingFoldsCase() {
        let lower = KeyNamer.identity(keyCode: aKeyCode, characters: "a")
        let upper = KeyNamer.identity(keyCode: aKeyCode, characters: "A")

        XCTAssertEqual(lower, upper)
        XCTAssertEqual(lower.symbol, "A")
    }

    func testPunctuationIsNamedForTheStatisticsList() {
        XCTAssertEqual(KeyNamer.identity(keyCode: 47, characters: ".").name, "Period")
        XCTAssertEqual(KeyNamer.identity(keyCode: 47, characters: ".").symbol, ".")
    }

    // MARK: - Modifier notation

    func testModifierPrefixUsesApplesOrder() {
        XCTAssertEqual(KeyNamer.modifierPrefix([.command, .shift, .option, .control]), "⌃⌥⇧⌘")
        XCTAssertEqual(KeyNamer.modifierPrefix([]), "")
    }
}
