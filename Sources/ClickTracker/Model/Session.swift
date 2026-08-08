import SwiftUI

/// Everything recorded since the counters were last reset: per-key totals plus
/// the short tail of recent presses the overlay renders.
@MainActor
@Observable
final class Session {

    /// How many chips the overlay keeps around. The panel scrolls, so this is
    /// how far back you can scroll rather than how much fits on screen.
    private static let maxVisibleStrokes = 150
    /// Presses of the same key further apart than this start a new chip instead
    /// of bumping the previous chip's repeat count.
    private static let repeatCollapseWindow: TimeInterval = 1.5

    /// Upper bound on the replay history. At a sustained 300 presses a minute
    /// that is around ten hours, and it keeps a long session from growing
    /// without limit.
    private static let maxTimelineLength = 200_000

    private(set) var counts: [KeyIdentity: Int] = [:]
    private(set) var lastPressed: [KeyIdentity: Date] = [:]
    private(set) var totalPresses = 0
    private(set) var startedAt = Date()
    private(set) var recent: [DisplayStroke] = []

    /// Presses per physical key, for lighting up the virtual keyboard. Kept
    /// alongside `counts` because a key code says where a key is, while an
    /// identity says what it types.
    private(set) var countsByKeyCode: [UInt16: Int] = [:]
    /// Every press in order, for replay.
    private(set) var timeline: [TimedKeystroke] = []

    private var nextStrokeID = 0
    private var lastStrokeAt = Date.distantPast

    var busiestKeyCodeCount: Int { countsByKeyCode.values.max() ?? 0 }

    /// Counts and shows a press, and returns the id of the chip it landed on -
    /// which may be an existing chip whose repeat count just went up. Naming a
    /// shortcut later needs to know which chip to name.
    /// - Parameter collapsing: whether a repeat of the same key should bump the
    ///   previous chip's count instead of starting a new one. False where the
    ///   keys are a language rather than typing: `dd` is one command, not `d`
    ///   twice, and `d ×2` beside "delete 3 lines" reads as two counts that
    ///   disagree with each other.
    @discardableResult
    func record(_ stroke: Keystroke, collapsing: Bool = true) -> Int {
        let now = Date()
        counts[stroke.identity, default: 0] += 1
        countsByKeyCode[stroke.keyCode, default: 0] += 1
        lastPressed[stroke.identity] = now
        totalPresses += 1

        if timeline.count < Self.maxTimelineLength {
            timeline.append(TimedKeystroke(
                keyCode: stroke.keyCode,
                label: stroke.label,
                offset: now.timeIntervalSince(startedAt)
            ))
        }

        var landed = 0
        withAnimation(.snappy(duration: 0.16)) {
            landed = append(stroke, at: now, collapsing: collapsing)
        }
        lastStrokeAt = now
        return landed
    }

    /// Adds the press to the overlay tail, and returns the id of the chip that
    /// now represents it.
    @discardableResult
    private func append(_ stroke: Keystroke, at now: Date, collapsing: Bool) -> Int {
        if var last = recent.last {
            // "aaaa" reads better as one chip with ×4.
            if collapsing, last.label == stroke.label, now.timeIntervalSince(lastStrokeAt) < Self.repeatCollapseWindow {
                last.repeatCount += 1
                recent[recent.count - 1] = last
                return last.id
            }
            // A modifier chip that grew into a longer one (⇧ → ⇧⌘ → ⇧⌘S)
            // should be replaced rather than left dangling next to its own combo.
            if last.isModifierOnly, last.repeatCount == 1, stroke.label.hasPrefix(last.label) {
                recent.removeLast()
            }
        }

        nextStrokeID += 1
        recent.append(DisplayStroke(
            id: nextStrokeID,
            label: stroke.label,
            isModifierOnly: stroke.isModifierOnly,
            repeatCount: 1
        ))
        if recent.count > Self.maxVisibleStrokes {
            recent.removeFirst(recent.count - Self.maxVisibleStrokes)
        }
        return nextStrokeID
    }

    /// Names a chip that is already on screen.
    ///
    /// Silently does nothing when the chip has gone, which is the normal case
    /// for a shortcut pressed just before the panel cleared itself: the lookup
    /// is slower than the chip is short-lived, and a name arriving late is not
    /// worth resurrecting anything for.
    func describe(_ id: Int, as action: String) {
        guard let index = recent.firstIndex(where: { $0.id == id }) else { return }
        guard recent[index].action != action else { return }
        withAnimation(.snappy(duration: 0.2)) {
            recent[index].action = action
        }
    }

    /// Clears the overlay tail. Counters are untouched.
    func clearRecent() {
        guard !recent.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.28)) {
            recent = []
        }
    }

    /// Starts a fresh session.
    func reset() {
        counts = [:]
        countsByKeyCode = [:]
        timeline = []
        lastPressed = [:]
        totalPresses = 0
        startedAt = Date()
        clearRecent()
    }

    // MARK: - Export

    /// Ranked tallies, highest first, ties broken by name so the order is stable.
    var ranked: [(key: KeyIdentity, count: Int)] {
        counts
            .map { (key: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                lhs.count == rhs.count ? lhs.key.name < rhs.key.name : lhs.count > rhs.count
            }
    }

    func exportCSV() -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["Key,Name,Count,Last Pressed"]
        for entry in ranked {
            let pressed = lastPressed[entry.key].map { formatter.string(from: $0) } ?? ""
            lines.append([
                csvField(entry.key.symbol),
                csvField(entry.key.name),
                String(entry.count),
                pressed,
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func csvField(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
