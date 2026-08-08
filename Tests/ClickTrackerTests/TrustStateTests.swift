import XCTest
@testable import ClickTracker

@MainActor
final class TrustStateTests: XCTestCase {

    // These drive `refresh()` directly rather than waiting on the timer: the
    // polling interval is not what is worth asserting on, the transitions are.

    func testStartsFromTheProbe() {
        XCTAssertTrue(TrustState(probe: { true }).isTrusted)
        XCTAssertFalse(TrustState(probe: { false }).isTrusted)
    }

    func testReportsAGrantArrivingWhileRunning() {
        var trusted = false
        let state = TrustState(probe: { trusted })
        var reported: [Bool] = []
        state.onChange = { reported.append($0) }

        trusted = true
        state.refresh()

        XCTAssertTrue(state.isTrusted)
        XCTAssertEqual(reported, [true])
    }

    /// A rebuild or a flipped switch in System Settings revokes the grant with
    /// no notification, so the loss has to be noticed the same way.
    func testReportsARevokedGrant() {
        var trusted = true
        let state = TrustState(probe: { trusted })
        var reported: [Bool] = []
        state.onChange = { reported.append($0) }

        trusted = false
        state.refresh()

        XCTAssertFalse(state.isTrusted)
        XCTAssertEqual(reported, [false])
    }

    /// Polling twice a second must not restart the monitors twice a second.
    func testUnchangedPollsAreSilent() {
        let state = TrustState(probe: { false })
        var reported: [Bool] = []
        state.onChange = { reported.append($0) }

        state.refresh()
        state.refresh()
        state.refresh()

        XCTAssertEqual(reported, [])
    }

    func testReportsEveryFlipInOrder() {
        var trusted = false
        let state = TrustState(probe: { trusted })
        var reported: [Bool] = []
        state.onChange = { reported.append($0) }

        for next in [true, true, false, true] {
            trusted = next
            state.refresh()
        }

        XCTAssertEqual(reported, [true, false, true])
    }
}
