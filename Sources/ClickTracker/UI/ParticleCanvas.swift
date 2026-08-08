import SwiftUI

/// Draws every speck in flight, in one canvas driven by one clock.
///
/// One clock rather than an animation per speck: a burst is a few dozen things
/// moving at once, and a few dozen animated SwiftUI views would cost more to
/// keep track of than to draw. The clock stops itself the moment the field is
/// empty, so a panel nobody is typing at redraws exactly never.
struct ParticleCanvas: View {

    let effects: TypingEffects
    /// Passed in already built so the blending is not redone on every frame.
    let tints: ParticleTints

    var body: some View {
        // Read here rather than inside the canvas so the dependency is on the
        // view, which is what tells SwiftUI to come back when a burst lands.
        let specks = effects.field.particles

        TimelineView(.animation(paused: specks.isEmpty)) { timeline in
            Canvas { context, size in
                draw(specks, into: &context, size: size, at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        // The specks are decoration over the keys; nothing about them should
        // stand between the pointer and the panel underneath.
        .allowsHitTesting(false)
    }

    private func draw(_ specks: [Particle], into context: inout GraphicsContext, size: CGSize, at now: TimeInterval) {
        // The same reason the chips carry shadows: most of the time there is no
        // panel behind any of this, only whatever the desktop happens to be.
        context.addFilter(.shadow(color: .black.opacity(0.5), radius: 1.5))

        for speck in specks where speck.isAlive(at: now) {
            let point = speck.position(at: now)
            let alpha = speck.opacity(at: now) * edgeFade(point, in: size)
            guard alpha > 0.02 else { continue }

            var layer = context
            layer.opacity = alpha
            layer.translateBy(x: point.x, y: point.y)

            let colour = colour(for: speck)
            switch speck.shape {
            case .spark:
                let box = CGRect(x: -speck.size / 2, y: -speck.size / 2, width: speck.size, height: speck.size)
                layer.fill(Path(ellipseIn: box), with: .color(colour))

            case .shard:
                layer.rotate(by: .radians(speck.angle(at: now)))
                let box = CGRect(
                    x: -speck.size / 2,
                    y: -speck.size * 0.7,
                    width: speck.size,
                    height: speck.size * 1.4
                )
                layer.fill(Path(roundedRect: box, cornerRadius: speck.size * 0.3), with: .color(colour))
            }
        }
    }

    private func colour(for speck: Particle) -> Color {
        let ladder = tints.ladder(for: speck.tint)
        guard !ladder.isEmpty else { return .white }
        let step = Int((speck.tintMix * Double(ladder.count - 1)).rounded())
        return ladder[min(ladder.count - 1, max(0, step))]
    }

    /// Fades a speck out as it nears the edge of the panel.
    ///
    /// The window clips hard at its border, so a speck that flew past it would
    /// be sliced in half rather than leave the frame - which reads as a
    /// rendering fault, not as something flying away.
    private func edgeFade(_ point: CGPoint, in size: CGSize) -> Double {
        let margin: CGFloat = 12
        let distance = min(
            min(point.x, size.width - point.x),
            min(point.y, size.height - point.y)
        )
        return Double(max(0, min(margin, distance)) / margin)
    }
}
