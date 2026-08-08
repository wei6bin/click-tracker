import Foundation

/// The combo meter: how hard the keyboard is being worked right now, as a
/// number from 0 to 1.
///
/// Presses close together add heat, presses far apart add almost none, and heat
/// bleeds away on its own with a fixed half-life. Nothing has to notice that
/// the typing stopped - the decay is a function of the clock, so asking for the
/// heat at any moment gives the right answer whether or not anything was
/// running in between.
struct TypingRhythm: Equatable {

    /// A gap at or below this is flat-out typing and earns the full increment.
    var fastGap: TimeInterval = 0.16
    /// A gap at or above this earns nothing. That is thinking, not typing.
    var slowGap: TimeInterval = 0.85
    /// What one flat-out press adds. Five in a row saturate the meter, which is
    /// about half a second of real typing - long enough not to fire on a stray
    /// double tap, short enough to be lit before a word is finished.
    var gain: Double = 0.2
    /// How long heat takes to halve while nothing is being typed.
    var halfLife: TimeInterval = 0.9

    private var storedHeat: Double = 0
    private var lastPress: Date?

    /// Heat as of `now`, with the decay since the last press applied.
    func heat(at now: Date) -> Double {
        guard let lastPress else { return 0 }
        let elapsed = max(0, now.timeIntervalSince(lastPress))
        return storedHeat * pow(0.5, elapsed / halfLife)
    }

    /// Records a press and returns the heat it leaves behind.
    @discardableResult
    mutating func register(at now: Date) -> Double {
        // The first press after a pause has no gap to be judged on, so it earns
        // nothing: a combo has to be built, and one key is not a combo.
        let earned = lastPress.map { contribution(forGap: max(0, now.timeIntervalSince($0))) } ?? 0
        storedHeat = min(1, heat(at: now) + earned)
        lastPress = now
        return storedHeat
    }

    mutating func reset() {
        storedHeat = 0
        lastPress = nil
    }

    private func contribution(forGap gap: TimeInterval) -> Double {
        guard gap < slowGap else { return 0 }
        guard gap > fastGap else { return gain }
        return gain * (slowGap - gap) / (slowGap - fastGap)
    }
}
