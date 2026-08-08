import CoreGraphics
import Foundation
import Observation

/// The rings drawn on one display where clicks land.
///
/// One of these per screen rather than one for the desktop: a ripple is drawn
/// in the coordinates of the canvas showing it, and a canvas cannot span two
/// displays that are different sizes and not aligned. Each screen's layer keeps
/// its own field, and a click is routed to whichever one it happened on.
///
/// Deliberately separate from `TypingEffects`, which is about what the *panel*
/// does. These two never share a field: the panel's specks are laid out in a
/// window a couple of inches across that clips them, and these are laid out on
/// a display.
@MainActor
@Observable
final class ClickRipples {

    /// How long the modifier badge stays up. Long enough to read `⇧⌘`, short
    /// enough that a run of shift-clicks does not stack into a wall of text.
    private static let badgeLifetime: TimeInterval = 0.85

    /// Specks in flight. Read by the canvas; nothing else should touch it.
    private(set) var field = ParticleField()

    /// What was held down as the click landed, if anything was.
    private(set) var badge: Badge?

    @ObservationIgnored private var rng = SplitMix64(seed: 0xC11C_C11C)
    @ObservationIgnored private var sweep: Task<Void, Never>?

    /// The modifiers held during a click, drawn beside the ring.
    ///
    /// A shift-click and a plain click leave the same mark on screen and mean
    /// entirely different things, so the ring alone would be telling the viewer
    /// something untrue by omission.
    struct Badge: Equatable {
        var text: String
        /// Canvas coordinates, y downward - the click point itself. The canvas
        /// decides where to put the label relative to it, because only the
        /// canvas knows where the edges of the display are.
        var origin: CGPoint
        var birth: TimeInterval
        var lifetime: TimeInterval

        /// Holds full for the first half, then fades. A label that started
        /// fading immediately would be unreadable for the half of its life it
        /// most needs to be read.
        func opacity(at now: TimeInterval) -> Double {
            let progress = min(1, max(0, (now - birth) / lifetime))
            return progress < 0.5 ? 1 : 1 - (progress - 0.5) * 2
        }

        func isDead(at now: TimeInterval) -> Bool { now >= birth + lifetime }
    }

    /// True when there is nothing left to draw, which is the cue to stop the
    /// canvas clock and take the window off screen.
    var isQuiet: Bool { field.isEmpty && badge == nil }

    /// Opens a ring at a point already converted into this screen's canvas
    /// coordinates.
    func note(_ click: ClickEvent, at point: CGPoint) {
        let now = Date.timeIntervalSinceReferenceDate
        field.emit(ParticleBurst.ripple(at: point, button: click.button, at: now, using: &rng), at: now)

        badge = click.isPlain
            ? nil
            : Badge(text: click.modifiers, origin: point, birth: now, lifetime: Self.badgeLifetime)

        scheduleSweep()
    }

    func clear() {
        sweep?.cancel()
        sweep = nil
        field.removeAll()
        badge = nil
    }

    /// Empties the field once the last speck has died.
    ///
    /// Without this the canvas would keep a clock running over a list of dead
    /// particles, and a full-screen window would sit above every other window
    /// on the machine redrawing nothing.
    private func scheduleSweep() {
        sweep?.cancel()

        let quietsAt = max(field.quietsAt ?? 0, badge.map { $0.birth + $0.lifetime } ?? 0)
        guard quietsAt > 0 else { return }

        let wait = quietsAt - Date.timeIntervalSinceReferenceDate
        sweep = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let self else { return }

            let now = Date.timeIntervalSinceReferenceDate
            field.reap(at: now)
            if let badge, badge.isDead(at: now) { self.badge = nil }
            if !isQuiet { scheduleSweep() }
        }
    }
}
