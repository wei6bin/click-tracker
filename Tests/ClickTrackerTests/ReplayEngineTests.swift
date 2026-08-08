import XCTest
@testable import ClickTracker

@MainActor
final class ReplayEngineTests: XCTestCase {

    private func stroke(_ keyCode: UInt16, at offset: TimeInterval) -> TimedKeystroke {
        TimedKeystroke(keyCode: keyCode, label: "K\(keyCode)", offset: offset)
    }

    /// Compressed times accumulate through repeated subtraction, so they carry
    /// the usual binary-floating-point drift.
    private func assertTimes(
        _ engine: ReplayEngine,
        _ expected: [TimeInterval],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let actual = engine.events.map(\.time)
        XCTAssertEqual(actual.count, expected.count, file: file, line: line)
        for (a, e) in zip(actual, expected) {
            XCTAssertEqual(a, e, accuracy: 0.0001, file: file, line: line)
        }
    }

    func testEmptyTimeline() {
        let engine = ReplayEngine()
        engine.load(from: [])

        XCTAssertTrue(engine.isEmpty)
        XCTAssertEqual(engine.duration, 0)
        XCTAssertTrue(engine.activeKeyCodes.isEmpty)
    }

    /// A long idle stretch should shrink to the cap rather than being replayed
    /// in full, while short gaps are kept exactly.
    func testLongGapsAreCompressed() {
        let engine = ReplayEngine()
        engine.load(from: [
            stroke(1, at: 0),
            stroke(2, at: 0.2),
            stroke(3, at: 45),
        ])

        assertTimes(engine, [0, 0.2, 1.2])
        XCTAssertEqual(engine.duration, 1.2, accuracy: 0.0001)
    }

    func testTimelineStartingAtNonZeroOffsetIsRebased() {
        let engine = ReplayEngine()
        engine.load(from: [stroke(1, at: 12), stroke(2, at: 12.3)])

        assertTimes(engine, [0, 0.3])
    }

    /// Only presses inside the flash window behind the playhead stay lit, so a
    /// key does not linger once the playhead has moved past it.
    func testActiveKeysFollowThePlayhead() {
        let engine = ReplayEngine()
        engine.load(from: [
            stroke(10, at: 0),
            stroke(20, at: 0.5),
            stroke(30, at: 1.0),
        ])

        engine.seek(to: 0.5)
        XCTAssertEqual(engine.activeKeyCodes, [20])

        // Well past the second press and short of the third: nothing is lit.
        engine.seek(to: 0.8)
        XCTAssertTrue(engine.activeKeyCodes.isEmpty)

        engine.seek(to: 1.0)
        XCTAssertEqual(engine.activeKeyCodes, [30])
    }

    /// Two presses close enough together light up at once, which is what makes
    /// fast typing readable rather than a flicker.
    func testSimultaneousPressesLightTogether() {
        let engine = ReplayEngine()
        engine.load(from: [stroke(10, at: 0), stroke(20, at: 0.05)])

        engine.seek(to: 0.05)
        XCTAssertEqual(engine.activeKeyCodes, [10, 20])
    }

    func testSeekIsClampedToTheTimeline() {
        let engine = ReplayEngine()
        engine.load(from: [stroke(1, at: 0), stroke(2, at: 0.4)])

        engine.seek(to: -10)
        XCTAssertEqual(engine.playhead, 0)

        engine.seek(to: 99)
        XCTAssertEqual(engine.playhead, engine.duration)
    }

    func testPressesPlayedCountsEverythingUpToThePlayhead() {
        let engine = ReplayEngine()
        engine.load(from: [
            stroke(1, at: 0),
            stroke(2, at: 0.3),
            stroke(3, at: 0.6),
        ])

        engine.seek(to: 0)
        XCTAssertEqual(engine.pressesPlayed, 1)

        engine.seek(to: 0.45)
        XCTAssertEqual(engine.pressesPlayed, 2)

        engine.seek(to: engine.duration)
        XCTAssertEqual(engine.pressesPlayed, 3)
    }

    func testCurrentLabelReportsTheMostRecentPress() {
        let engine = ReplayEngine()
        engine.load(from: [stroke(1, at: 0), stroke(2, at: 0.5)])

        engine.seek(to: 0.4)
        XCTAssertEqual(engine.currentLabel, "K1")

        engine.seek(to: 0.5)
        XCTAssertEqual(engine.currentLabel, "K2")
    }

    /// Reloading over an existing replay must not leave the old playhead behind.
    func testReloadRewinds() {
        let engine = ReplayEngine()
        engine.load(from: [stroke(1, at: 0), stroke(2, at: 0.5)])
        engine.seek(to: 0.5)

        engine.load(from: [stroke(9, at: 0)])
        XCTAssertEqual(engine.playhead, 0)
        XCTAssertEqual(engine.events.count, 1)
    }
}
