import SwiftUI

/// Draws every speck the overlay panel has in flight, in one canvas driven by
/// one clock.
///
/// One clock rather than an animation per speck: a burst is a few dozen things
/// moving at once, and a few dozen animated SwiftUI views would cost more to
/// keep track of than to draw. The clock stops itself the moment the field is
/// empty, so a panel nobody is typing at redraws exactly never.
struct ParticleCanvas: View {

    /// How near the panel's border a speck starts fading. The window clips hard
    /// at its edge, so a speck that flew past it would be sliced in half rather
    /// than leave the frame.
    private static let fadeMargin: CGFloat = 12

    let effects: TypingEffects
    /// Passed in already built so the blending is not redone on every frame.
    let tints: ParticleTints

    var body: some View {
        // Read here rather than inside the canvas so the dependency is on the
        // view, which is what tells SwiftUI to come back when a burst lands.
        let specks = effects.field.particles

        TimelineView(.animation(paused: specks.isEmpty)) { timeline in
            Canvas { context, size in
                ParticleDrawing.draw(
                    specks,
                    into: &context,
                    size: size,
                    tints: tints,
                    fadeMargin: Self.fadeMargin,
                    at: timeline.date.timeIntervalSinceReferenceDate
                )
            }
        }
        // The specks are decoration over the keys; nothing about them should
        // stand between the pointer and the panel underneath.
        .allowsHitTesting(false)
    }
}
