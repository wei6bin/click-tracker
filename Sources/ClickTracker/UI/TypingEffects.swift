import CoreGraphics
import Observation
import SwiftUI

/// A single kick delivered to the stack of keys. Carries a count so that two
/// identical kicks in a row still read as two things happening.
struct TypingImpulse: Equatable {
    var count = 0
    var amount: CGFloat = 0
}

/// What the overlay does beyond showing the key: the kick the stack takes, the
/// glow that builds while typing is fast, and the specks thrown when a key
/// arrives or leaves.
///
/// Two signals feed it, and they are deliberately different things:
///
/// - **The press.** `noteKeystroke` is called for every physical press, which
///   includes the ones that collapse into an existing chip's `×3` and so never
///   produce a chip of their own. The kick and the combo meter hang off this,
///   because they are about the typing rather than about the key.
/// - **The chips.** `sync` and `updateFrames` report what is actually on screen
///   and where. Anything that has to be thrown *from* a key hangs off this,
///   because until the panel has laid the chip out there is no place to throw
///   it from.
@MainActor
@Observable
final class TypingEffects {

    /// Specks in flight. Read by the canvas; nothing else should touch it.
    private(set) var field = ParticleField()

    /// 0 to 1, how hard the keyboard is being worked.
    ///
    /// Driven by `withAnimation` rather than by a clock. SwiftUI then
    /// interpolates the glow on the render thread, so a burst of typing costs
    /// two view updates rather than sixty a second - and the chips, which are
    /// expensive to lay out, never get re-evaluated per frame.
    private(set) var heat: Double = 0

    /// The most recent kick. The overlay animates it out through keyframes.
    private(set) var impulse = TypingImpulse()

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var rhythm = TypingRhythm()
    @ObservationIgnored private var rng = SplitMix64(seed: 0x5EED_1234)

    /// Where each chip currently is, in the panel's coordinates. Kept past a
    /// chip's removal for exactly as long as it takes to burst it: the frame is
    /// the only record of where the thing that just left used to be.
    @ObservationIgnored private var frames: [Int: CGRect] = [:]
    @ObservationIgnored private var strokes: [DisplayStroke] = []
    @ObservationIgnored private var bounds: CGSize = .zero

    /// A chip that has just landed and is waiting for the panel to say where it
    /// went, so that its burst can be thrown from the right place.
    @ObservationIgnored private var pending: (strokeID: Int, accent: StrokeAccent)?

    @ObservationIgnored private var sweep: Task<Void, Never>?
    @ObservationIgnored private var cooldown: Task<Void, Never>?

    /// Chips burst at once when the whole panel is cleared. A quiet panel
    /// dissolving is the effect; a hundred and fifty chips dissolving is a
    /// firework, and not one anybody asked for.
    private static let maxSimultaneousBursts = 10

    init(settings: AppSettings) {
        self.settings = settings
    }

    var intensity: EffectIntensity { settings.effectIntensity }

    /// The colour the specks and the glow borrow, so the overlay and the replay
    /// keyboard are visibly the same app.
    var theme: KeyboardTheme { settings.keyboardTheme }

    /// True when there is nothing in flight, which is the canvas's cue to stop
    /// asking for frames.
    var isQuiet: Bool { field.isEmpty }

    // MARK: - The press

    /// Called for every physical press, before the chip for it exists.
    func noteKeystroke(_ stroke: Keystroke) {
        guard intensity.isOn else { return }

        let now = Date()
        rhythm.register(at: now)
        setHeat(rhythm.heat(at: now))

        let accent = StrokeAccent(label: stroke.label, isModifierOnly: stroke.isModifierOnly)
        impulse = TypingImpulse(count: impulse.count + 1, amount: accent.jostle * intensity.scale)
    }

    private func setHeat(_ value: Double) {
        withAnimation(.easeOut(duration: 0.14)) { heat = value }

        cooldown?.cancel()
        guard value > 0.01 else { return }
        // Long enough that the gaps inside ordinary typing never trip it, short
        // enough that stopping mid-sentence puts the glow out while you are
        // still looking at the panel.
        cooldown = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(340))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.7)) { self.heat = 0 }
            // Cleared as well as faded, so the next burst has to build its own
            // heat rather than resuming from where the last one stopped.
            rhythm.reset()
        }
    }

    // MARK: - The chips

    /// Reconciles the chips on screen with the ones that were there a moment
    /// ago, and queues the bursts that need to know where a chip actually is.
    func sync(with strokes: [DisplayStroke]) {
        defer { self.strokes = strokes }
        guard intensity.isOn else {
            pending = nil
            return
        }

        let previous = self.strokes
        let previousIDs = Set(previous.map(\.id))
        let currentIDs = Set(strokes.map(\.id))

        let added = strokes.filter { !previousIDs.contains($0.id) }
        let removed = previous.filter { !currentIDs.contains($0.id) }

        // A modifier chip growing into the shortcut it started (`⇧` → `⇧⌘S`)
        // takes one chip away and puts another in its place in the same breath.
        // That is one press being rewritten, not a key leaving, so it gets no
        // burst - otherwise every shortcut would shatter its own prefix.
        let rewritten = removed.count == 1 && added.contains { $0.label.hasPrefix(removed[0].label) }
        if !rewritten { disintegrate(removed) }

        if let landed = strokes.last, !previousIDs.contains(landed.id) {
            pending = (landed.id, StrokeAccent(label: landed.label, isModifierOnly: landed.isModifierOnly))
        }
        frames = frames.filter { currentIDs.contains($0.key) }
    }

    /// Chip geometry as the panel lays it out.
    func updateFrames(_ incoming: [Int: CGRect], bounds: CGSize) {
        self.bounds = bounds
        guard intensity.isOn else { return }
        frames.merge(incoming) { _, new in new }

        guard let pending, let frame = frames[pending.strokeID], isOnScreen(frame) else { return }
        self.pending = nil
        // Hopped off the layout pass that reported the geometry: emitting here
        // would mean changing what the panel draws while it is being drawn.
        let accent = pending.accent
        Task { @MainActor [weak self] in self?.fire(accent, at: frame) }
    }

    /// Re-reads the setting, and clears anything the old one left behind.
    func settingsChanged() {
        guard !intensity.isOn else { return }
        clear()
    }

    func reset() {
        clear()
        withAnimation(.easeOut(duration: 0.2)) { heat = 0 }
    }

    private func clear() {
        sweep?.cancel()
        cooldown?.cancel()
        rhythm.reset()
        field.removeAll()
        frames.removeAll()
        strokes = []
        pending = nil
    }

    // MARK: - Emission

    private func fire(_ accent: StrokeAccent, at frame: CGRect) {
        let now = Date.timeIntervalSinceReferenceDate
        switch accent {
        case .click:
            // The one burst that fires below `full`. It is the click's whole
            // identity rather than an embellishment on it - and it gives
            // nothing away, because a click is never withheld: where you
            // clicked is not what you typed.
            emit(ParticleBurst.portal(around: frame, at: now, scale: intensity.scale, using: &rng), at: now)

        case .erase:
            emit(ParticleBurst.implosion(into: frame, at: now, scale: intensity.scale, using: &rng), at: now)

        case .light, .heavy:
            guard intensity.showsArrivalSparks else { return }
            let weight = accent == .heavy ? 1.25 : 1
            emit(ParticleBurst.impact(of: frame, at: now, scale: intensity.scale * weight, using: &rng), at: now)
        }
    }

    private func disintegrate(_ removed: [DisplayStroke]) {
        // Only what was actually in view. A chip scrolled out of sight, or
        // dropped off the back of the tail the overlay keeps, was never on
        // screen to come apart.
        let frames = removed.compactMap { self.frames[$0.id] }.filter(isOnScreen)
        guard !frames.isEmpty else { return }

        let now = Date.timeIntervalSinceReferenceDate
        var specks: [Particle] = []
        // Kept to the last few, which are the ones nearest the bottom of the
        // panel and so the ones the eye was on.
        for frame in frames.suffix(Self.maxSimultaneousBursts) {
            specks += ParticleBurst.disintegration(of: frame, at: now, scale: intensity.scale, using: &rng)
        }
        emit(specks, at: now)
    }

    private func emit(_ specks: [Particle], at now: TimeInterval) {
        guard !specks.isEmpty else { return }
        field.emit(specks, at: now)
        scheduleSweep()
    }

    /// Empties the field once the last speck has died.
    ///
    /// Without this the canvas would keep a clock running over a list of dead
    /// particles, and the whole point of the field is that it costs nothing
    /// between bursts - this panel sits above every other window all day.
    private func scheduleSweep() {
        sweep?.cancel()
        guard let quietsAt = field.quietsAt else { return }

        let wait = quietsAt - Date.timeIntervalSinceReferenceDate
        sweep = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let self else { return }
            field.reap(at: Date.timeIntervalSinceReferenceDate)
            if !field.isEmpty { scheduleSweep() }
        }
    }

    /// Whether a chip frame is somewhere the panel would actually show it.
    /// Chips scrolled above the top still have frames, just negative ones.
    private func isOnScreen(_ frame: CGRect) -> Bool {
        guard frame.width > 0, frame.height > 0 else { return false }
        guard bounds != .zero else { return true }
        return frame.maxY > 0 && frame.minY < bounds.height
    }
}
