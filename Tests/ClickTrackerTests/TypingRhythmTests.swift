import XCTest
@testable import ClickTracker

final class TypingRhythmTests: XCTestCase {

    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func at(_ offset: TimeInterval) -> Date {
        start.addingTimeInterval(offset)
    }

    // MARK: - Building

    func testNothingTypedIsNoHeat() {
        XCTAssertEqual(TypingRhythm().heat(at: start), 0)
    }

    /// One key is not a combo. The first press has no gap to be judged on, and
    /// guessing at one would light the panel up for a single keystroke.
    func testTheFirstPressEarnsNothing() {
        var rhythm = TypingRhythm()

        XCTAssertEqual(rhythm.register(at: start), 0)
    }

    func testFlatOutTypingSaturatesTheMeter() {
        var rhythm = TypingRhythm()
        var heat: Double = 0

        // Around eight presses, because heat is decaying the whole time it is
        // being built: a combo has to be sustained rather than merely started.
        for step in 0...8 {
            heat = rhythm.register(at: at(Double(step) * 0.1))
        }

        XCTAssertEqual(heat, 1, accuracy: 0.0001)
    }

    /// Sustained typing is what lights the panel. A handful of quick keys and
    /// then a pause should leave it part-lit, not saturated.
    func testAShortBurstOnlyPartlyLightsIt() {
        var rhythm = TypingRhythm()
        var heat: Double = 0
        for step in 0...3 {
            heat = rhythm.register(at: at(Double(step) * 0.1))
        }

        XCTAssertGreaterThan(heat, 0.2)
        XCTAssertLessThan(heat, 0.7)
    }

    /// The gap between two presses is the whole signal, so a press that lands
    /// inside the fast window and one that lands outside the slow one must not
    /// be worth the same.
    func testASlowPressEarnsNothing() {
        var rhythm = TypingRhythm()
        rhythm.register(at: start)

        XCTAssertEqual(rhythm.register(at: at(2)), 0)
    }

    func testAMiddlingGapEarnsPartOfTheIncrement() {
        var rhythm = TypingRhythm()
        rhythm.register(at: start)

        // Halfway between the fast and slow gaps earns half the increment.
        let middle = (rhythm.fastGap + rhythm.slowGap) / 2
        XCTAssertEqual(rhythm.register(at: at(middle)), rhythm.gain / 2, accuracy: 0.0001)
    }

    // MARK: - Decay

    /// The decay is a function of the clock rather than of anything ticking, so
    /// asking after a long silence has to give the same answer as asking after
    /// a short one twice over.
    func testHeatHalvesOverTheHalfLife() {
        var rhythm = TypingRhythm()
        rhythm.register(at: start)
        let peak = rhythm.register(at: at(0.1))

        XCTAssertEqual(rhythm.heat(at: at(0.1 + rhythm.halfLife)), peak / 2, accuracy: 0.0001)
        XCTAssertEqual(rhythm.heat(at: at(0.1 + rhythm.halfLife * 2)), peak / 4, accuracy: 0.0001)
    }

    func testAPressResumesFromWhatIsLeftRatherThanFromThePeak() {
        var rhythm = TypingRhythm()
        rhythm.register(at: start)
        let peak = rhythm.register(at: at(0.1))

        // A gap of one half-life leaves half the heat, and is itself slow
        // enough to earn nothing back.
        let resumed = rhythm.register(at: at(0.1 + rhythm.halfLife))

        XCTAssertEqual(resumed, peak / 2, accuracy: 0.0001)
    }

    func testHeatNeverGoesAboveOne() {
        var rhythm = TypingRhythm()
        for step in 0...40 {
            rhythm.register(at: at(Double(step) * 0.01))
        }

        XCTAssertEqual(rhythm.heat(at: at(0.4)), 1, accuracy: 0.0001)
    }

    /// A clock that jumped backwards - a time zone change, a manual correction -
    /// must not hand back more heat than was ever earned.
    func testTimeRunningBackwardsDoesNotAmplify() {
        var rhythm = TypingRhythm()
        rhythm.register(at: at(1))
        let peak = rhythm.register(at: at(1.1))

        XCTAssertEqual(rhythm.heat(at: at(0)), peak, accuracy: 0.0001)
    }

    func testResetPutsItOut() {
        var rhythm = TypingRhythm()
        rhythm.register(at: start)
        rhythm.register(at: at(0.1))
        rhythm.reset()

        XCTAssertEqual(rhythm.heat(at: at(0.1)), 0)
        // And the press after a reset is a first press again.
        XCTAssertEqual(rhythm.register(at: at(0.2)), 0)
    }
}
