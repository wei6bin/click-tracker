import Foundation
import Observation

/// Plays a session's keystrokes back over time.
///
/// Real typing is mostly waiting, so the timeline is replayed on a compressed
/// clock: the gap between two presses is capped, which turns a coffee break
/// into a short pause instead of a dead minute.
@MainActor
@Observable
final class ReplayEngine {

    /// Longest pause the replay will sit through between two presses.
    private static let maxGap: TimeInterval = 1.0
    /// How long a key stays lit after it is passed.
    private static let flashDuration: TimeInterval = 0.16
    /// Playback runs off a display-rate timer rather than one timer per press,
    /// so scrubbing and speed changes stay exact.
    private static let tick: TimeInterval = 1.0 / 60

    struct Event {
        let keyCode: UInt16
        let label: String
        /// Position on the compressed clock.
        let time: TimeInterval
    }

    private(set) var events: [Event] = []
    private(set) var duration: TimeInterval = 0
    private(set) var isPlaying = false
    private(set) var playhead: TimeInterval = 0
    private(set) var activeKeyCodes: Set<UInt16> = []
    private(set) var currentLabel = ""

    var speed: Double = 1

    private var timer: Timer?

    var isEmpty: Bool { events.isEmpty }

    /// Index of the press the playhead has most recently passed, 1-based.
    var pressesPlayed: Int { indexOfFirstEvent(after: playhead) }

    // MARK: - Loading

    /// Rebuilds the replay from a session. Called each time the window opens so
    /// the replay covers everything typed up to that moment.
    func load(from timeline: [TimedKeystroke]) {
        stop()

        var compressed: TimeInterval = 0
        var previousOffset: TimeInterval?
        events = timeline.map { stroke in
            if let previous = previousOffset {
                compressed += min(stroke.offset - previous, Self.maxGap)
            }
            previousOffset = stroke.offset
            return Event(keyCode: stroke.keyCode, label: stroke.label, time: compressed)
        }
        duration = compressed
        playhead = 0
        refreshActiveKeys()
    }

    // MARK: - Transport

    func play() {
        guard !isEmpty, !isPlaying else { return }
        if playhead >= duration { playhead = 0 }

        isPlaying = true
        timer = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    func pause() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
    }

    func togglePlayback() {
        isPlaying ? pause() : play()
    }

    /// Stops playback and rewinds. Used when the replay is reloaded or the
    /// window goes away.
    func stop() {
        pause()
        playhead = 0
        activeKeyCodes = []
        currentLabel = ""
    }

    func seek(to time: TimeInterval) {
        playhead = min(max(time, 0), duration)
        refreshActiveKeys()
    }

    private func advance() {
        playhead += Self.tick * speed
        if playhead >= duration {
            playhead = duration
            pause()
        }
        refreshActiveKeys()
    }

    // MARK: - Lookup

    /// Everything inside the flash window behind the playhead is lit. Deriving
    /// this from the playhead rather than accumulating it as events fire is
    /// what makes scrubbing land on the right keys.
    private func refreshActiveKeys() {
        let upper = indexOfFirstEvent(after: playhead)
        let lower = indexOfFirstEvent(after: playhead - Self.flashDuration)

        activeKeyCodes = Set(events[lower..<upper].map(\.keyCode))
        currentLabel = upper > 0 ? events[upper - 1].label : ""
    }

    /// First index whose event time is greater than `time`, so the returned
    /// slice bound is also the count of events at or before it.
    private func indexOfFirstEvent(after time: TimeInterval) -> Int {
        var low = 0
        var high = events.count
        while low < high {
            let middle = (low + high) / 2
            if events[middle].time <= time {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}
