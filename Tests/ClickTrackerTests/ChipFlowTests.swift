import XCTest
@testable import ClickTracker

final class ChipFlowTests: XCTestCase {

    private let flow = ChipFlow(spacing: 10)

    private func chips(_ count: Int, width: CGFloat = 40, height: CGFloat = 20) -> [CGSize] {
        Array(repeating: CGSize(width: width, height: height), count: count)
    }

    // MARK: - Packing

    func testChipsWrapWhenTheRowIsFull() {
        // 40 + 10 + 40 = 90 fits in 100; a third would not.
        let rows = flow.rows(for: chips(5), width: 100)

        XCTAssertEqual(rows.map(\.indices), [[0, 1], [2, 3], [4]])
    }

    func testEverythingOnOneRowWhenThereIsRoom() {
        let rows = flow.rows(for: chips(3), width: 1000)

        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].indices, [0, 1, 2])
    }

    /// A panel narrower than a single chip must still lay it out rather than
    /// looping forever or dropping it.
    func testChipWiderThanThePanelGetsItsOwnRow() {
        let rows = flow.rows(for: chips(3, width: 200), width: 50)

        XCTAssertEqual(rows.map(\.indices), [[0], [1], [2]])
    }

    func testNoChipsMakesNoRows() {
        XCTAssertTrue(flow.rows(for: [], width: 100).isEmpty)
    }

    func testRowHeightIsTheTallestChipInIt() {
        let sizes = [
            CGSize(width: 40, height: 20),
            CGSize(width: 40, height: 33),
        ]
        let rows = flow.rows(for: sizes, width: 1000)

        XCTAssertEqual(rows[0].height, 33)
    }

    // MARK: - Fitting

    func testHeightCountsTheGapsBetweenRows() {
        let rows = flow.rows(for: chips(3), width: 40)

        // Three rows of 20, two gaps of 10.
        XCTAssertEqual(flow.height(of: rows), 80)
    }

    // MARK: - Dropping rows that do not fit

    /// Rows of 20 with gaps of 10: one row needs 20, two need 50, three need 80.
    private func stack(_ count: Int) -> [ChipFlow.Row] {
        flow.rows(for: chips(count), width: 40)
    }

    func testEverythingIsShownWhenItAllFits() {
        let rows = stack(3)

        XCTAssertEqual(flow.visibleRows(rows, within: 80).map(\.indices), [[0], [1], [2]])
    }

    /// The whole point: a panel with room for two and a half rows shows two.
    func testAPartlyFittingRowIsDroppedRatherThanSliced() {
        let rows = stack(3)

        XCTAssertEqual(flow.visibleRows(rows, within: 79).map(\.indices), [[1], [2]])
    }

    /// Which rows survive matters as much as how many. The key just pressed is
    /// the last one, so the oldest go first.
    func testTheNewestRowsAreTheOnesKept() {
        let rows = stack(5)

        XCTAssertEqual(flow.visibleRows(rows, within: 50).map(\.indices), [[3], [4]])
    }

    /// A row exactly filling the remaining space counts as fitting - an
    /// off-by-one here would drop a row for no reason on every exact fit.
    func testARowThatExactlyFitsIsKept() {
        let rows = stack(2)

        XCTAssertEqual(flow.visibleRows(rows, within: 50).count, 2)
    }

    /// Showing nothing looks identical to tracking having stopped, so the panel
    /// keeps the newest row even when it has no room for it.
    func testTheNewestRowSurvivesAPanelTooShortForIt() {
        let rows = stack(4)

        XCTAssertEqual(flow.visibleRows(rows, within: 5).map(\.indices), [[3]])
    }

    func testNoRowsToShowWhenNothingHasBeenTyped() {
        XCTAssertTrue(flow.visibleRows([], within: 500).isEmpty)
    }

    /// Rows are not all the same height - a chip with a `×12` badge is taller.
    /// Fitting has to measure each row rather than assume a uniform one.
    func testFittingMeasuresEachRowRatherThanAssumingOneHeight() {
        let sizes = [
            CGSize(width: 40, height: 40),
            CGSize(width: 40, height: 20),
            CGSize(width: 40, height: 20),
        ]
        let rows = flow.rows(for: sizes, width: 40)

        // The two short rows plus their gap need 50; adding the tall one needs 100.
        XCTAssertEqual(flow.visibleRows(rows, within: 60).map(\.indices), [[1], [2]])
    }

    /// The slice indexes back into the original rows, so a caller can tell what
    /// was dropped. The layout relies on this to park those chips off-screen.
    func testTheSliceKeepsItsPlaceInTheOriginalRows() {
        let visible = flow.visibleRows(stack(5), within: 50)

        XCTAssertEqual(visible.startIndex, 3)
    }

}
