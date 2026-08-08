import XCTest
@testable import ClickTracker

final class KeyboardLayoutTests: XCTestCase {

    /// Every row is laid out against the same unit width, so a row that does
    /// not add up would leave the board visibly ragged.
    func testEveryRowIsTheSameWidth() {
        for row in KeyboardLayout.rows {
            let total = row.slots.reduce(0) { $0 + $1.width }
            XCTAssertEqual(
                total,
                KeyboardLayout.unitsPerRow,
                accuracy: 0.0001,
                "row \(row.id) totals \(total) units"
            )
        }
    }

    /// A key code appearing twice would light two caps for one press.
    func testKeyCodesAreUnique() {
        var seen: Set<UInt16> = []
        for cap in allCaps {
            XCTAssertTrue(seen.insert(cap.keyCode).inserted, "duplicate key code \(cap.keyCode)")
        }
    }

    /// The mouse sentinels have to stay clear of the range real key codes use,
    /// or a click would be counted as some key on the board.
    func testMouseSentinelsDoNotCollideWithKeyCodes() {
        let keyboardCodes = allCaps
            .map(\.keyCode)
            .filter { $0 != KeyNamer.Mouse.leftKeyCode && $0 != KeyNamer.Mouse.rightKeyCode }

        XCTAssertFalse(keyboardCodes.contains(KeyNamer.Mouse.leftKeyCode))
        XCTAssertFalse(keyboardCodes.contains(KeyNamer.Mouse.rightKeyCode))
        XCTAssertTrue(keyboardCodes.allSatisfy { $0 < 0x80 })
    }

    /// The mouse is drawn separately, so its buttons must not also appear as
    /// key caps - that would light two places for one click.
    func testMouseButtonsAreNotKeyCaps() {
        let codes = Set(allCaps.map(\.keyCode))
        XCTAssertFalse(codes.contains(KeyNamer.Mouse.leftKeyCode))
        XCTAssertFalse(codes.contains(KeyNamer.Mouse.rightKeyCode))
    }

    /// The illustration is taller than the keys alone, or the mouse drawn below
    /// them would be scaled off the bottom edge.
    func testContentHeightLeavesRoomForTheMouse() {
        XCTAssertGreaterThan(KeyboardLayout.contentHeightUnits, KeyboardLayout.rowsHeightUnits)
        XCTAssertEqual(
            KeyboardLayout.contentHeightUnits,
            KeyboardLayout.rowsHeightUnits + KeyboardLayout.mouseGapUnits + KeyboardLayout.mouseHeightUnits,
            accuracy: 0.0001
        )
    }

    private var allCaps: [KeyboardLayout.KeyCap] {
        KeyboardLayout.rows.flatMap { row in
            row.slots.flatMap { slot -> [KeyboardLayout.KeyCap] in
                switch slot {
                case .key(let cap): [cap]
                case .stacked(let top, let bottom): [top, bottom]
                case .gap: []
                }
            }
        }
    }
}
