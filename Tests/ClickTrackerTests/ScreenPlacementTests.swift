import XCTest
@testable import ClickTracker

final class ScreenPlacementTests: XCTestCase {

    /// A main display and a second one parked to the left of it and lower down,
    /// which is where the sign errors live: negative origins on both axes.
    private let main = CGRect(x: 0, y: 0, width: 1512, height: 950)
    private let left = CGRect(x: -1920, y: -200, width: 1920, height: 1080)

    // MARK: - Which display

    func testAPointOnTheMainDisplayFindsIt() {
        XCTAssertEqual(ScreenPlacement.index(of: CGPoint(x: 700, y: 400), in: [main, left]), 0)
    }

    func testAPointOnASecondDisplayFindsThatOne() {
        XCTAssertEqual(ScreenPlacement.index(of: CGPoint(x: -1000, y: 300), in: [main, left]), 1)
    }

    /// The pointer can sit a hair outside every frame - the top row of the
    /// screen, or the gap between two displays that are not flush. Dropping
    /// those would make the ripple fail exactly at the edges, which is where
    /// people click on menus.
    func testAPointOffEveryDisplayFallsBackToTheNearest() {
        // Just above the main display's top edge.
        XCTAssertEqual(ScreenPlacement.index(of: CGPoint(x: 700, y: 951), in: [main, left]), 0)
        // Out beyond the left-hand one.
        XCTAssertEqual(ScreenPlacement.index(of: CGPoint(x: -4000, y: 300), in: [main, left]), 1)
    }

    func testNoDisplaysMeansNowhereToDraw() {
        XCTAssertNil(ScreenPlacement.index(of: .zero, in: []))
    }

    // MARK: - Where on it

    /// AppKit measures up from the bottom of the primary display; a canvas
    /// measures down from its own top edge. Get the flip wrong and every ripple
    /// lands as far from the pointer as the pointer is from the middle, which
    /// looks close enough on one screen to go unnoticed.
    func testTheVerticalAxisIsFlipped() {
        // 100 points up from the bottom of a 950-tall screen is 850 down from
        // its top.
        XCTAssertEqual(ScreenPlacement.inside(main, of: CGPoint(x: 700, y: 100)), CGPoint(x: 700, y: 850))
    }

    func testTheHorizontalAxisIsOnlyShifted() {
        XCTAssertEqual(ScreenPlacement.inside(left, of: CGPoint(x: -1000, y: 300)).x, 920)
    }

    /// A display with a negative origin on both axes is the case that catches a
    /// subtraction written the wrong way round.
    func testADisplayLeftOfAndBelowTheOriginConvertsBothWays() {
        let point = ScreenPlacement.inside(left, of: CGPoint(x: -1920, y: -200))

        // The bottom-left corner of that display is the bottom-left of its canvas.
        XCTAssertEqual(point, CGPoint(x: 0, y: 1080))
    }

    func testTheTopLeftCornerIsTheCanvasOrigin() {
        XCTAssertEqual(ScreenPlacement.inside(main, of: CGPoint(x: 0, y: 950)), .zero)
    }
}
