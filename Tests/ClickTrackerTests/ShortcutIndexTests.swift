import XCTest
@testable import ClickTracker

/// A menu written out by hand. The real one belongs to another process and no
/// test can build it, which is exactly why the walk takes a protocol.
private struct FakeMenu: MenuNode {
    var title: String?
    var chord: Chord?
    var children: [FakeMenu] = []

    static func item(_ title: String, _ chord: Chord? = nil, _ children: [FakeMenu] = []) -> FakeMenu {
        FakeMenu(title: title, chord: chord, children: children)
    }
}

final class ShortcutIndexTests: XCTestCase {

    private func command(_ character: Character, shift: Bool = false) -> Chord {
        Chord(character: character, menuModifiers: shift ? 1 : 0)
    }

    private var textEdit: FakeMenu {
        .item("menu bar", nil, [
            .item("File", nil, [.item("File", nil, [
                .item("Save", command("s")),
                .item("Save As…", command("s", shift: true)),
                .item("Open Recent", nil, [.item("Open Recent", nil, [
                    .item("notes.txt"),
                ])]),
            ])]),
            .item("Edit", nil, [.item("Edit", nil, [
                .item("Undo Typing", command("z")),
                .item("Cut", command("x")),
            ])]),
        ])
    }

    func testAShortcutIsFoundByItsChord() {
        let index = ShortcutIndex.build(from: textEdit)

        XCTAssertEqual(index.action(for: command("s")), "Save")
        XCTAssertEqual(index.action(for: command("s", shift: true)), "Save As…")
        XCTAssertEqual(index.action(for: command("z")), "Undo Typing")
    }

    /// The one that matters most: a shortcut nobody has bound comes back empty
    /// rather than guessing, so the chip stays as the chord it already showed.
    func testAnUnboundChordNamesNothing() {
        XCTAssertNil(ShortcutIndex.build(from: textEdit).action(for: command("q")))
    }

    /// Menus are full of entries with no key equivalent. Indexing those would
    /// fill the table with things no press can ever match.
    func testItemsWithNoShortcutAreSkipped() {
        let index = ShortcutIndex.build(from: textEdit)

        // Save, Save As…, Undo Typing, Cut - and nothing for the menu titles or
        // the recent document.
        XCTAssertEqual(index.count, 4)
    }

    func testAnEmptyMenuBarIndexesNothing() {
        XCTAssertTrue(ShortcutIndex.build(from: FakeMenu.item("menu bar")).isEmpty)
    }

    /// An item with a key equivalent but no name is not something that can be
    /// shown, so it must not displace one that could be.
    func testAnUnnamedItemDoesNotClaimAChord() {
        let menu = FakeMenu.item("menu bar", nil, [
            .item("File", nil, [.item("File", nil, [
                FakeMenu(title: nil, chord: command("s")),
                .item("Save", command("s")),
            ])]),
        ])

        XCTAssertEqual(ShortcutIndex.build(from: menu).action(for: command("s")), "Save")
    }

    /// Breadth first, so a chord listed both near the top and deep in a submenu
    /// is named by the shallower one - which is the plainer of the two.
    func testTheShallowestNameWins() {
        let menu = FakeMenu.item("menu bar", nil, [
            .item("File", nil, [.item("File", nil, [
                .item("Close", command("w")),
                .item("Deep", nil, [.item("Deep", nil, [
                    .item("Close Something Else", command("w")),
                ])]),
            ])]),
        ])

        XCTAssertEqual(ShortcutIndex.build(from: menu).action(for: command("w")), "Close")
    }

    /// Some apps carry thousands of items once recent documents and window
    /// lists are counted, and every step is a round trip to another process.
    /// The walk has to stop rather than turn one key press into a minute of
    /// traffic.
    func testTheWalkStopsAtTheCeiling() {
        let wide = FakeMenu.item("menu bar", nil, (0..<(ShortcutIndex.limit + 500)).map { index in
            .item("Item \(index)", Chord(virtualKey: UInt16(index % 60_000), menuModifiers: 0))
        })

        XCTAssertLessThanOrEqual(ShortcutIndex.build(from: wide).count, ShortcutIndex.limit)
    }

    /// A menu that fans out as it deepens would swamp a walk with no ceiling.
    /// Doubling at every level, this is over a thousand nodes by the tenth.
    func testADeeplyFanningMenuStillTerminatesAndStillNames() {
        var branch = FakeMenu.item("Leaf", command("l"))
        for _ in 0..<10 {
            branch = FakeMenu.item("Branch", nil, [branch, branch])
        }

        let index = ShortcutIndex.build(from: FakeMenu.item("menu bar", nil, [branch]))

        XCTAssertEqual(index.action(for: command("l")), "Leaf")
        XCTAssertLessThanOrEqual(index.count, ShortcutIndex.limit)
    }
}
