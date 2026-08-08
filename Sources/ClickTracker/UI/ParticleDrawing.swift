import SwiftUI

/// Draws specks into a graphics context.
///
/// Shared by the two canvases that have any, because they draw the same thing
/// and differ only in what surrounds it: one is a panel two inches across that
/// clips hard at its border, the other is a whole display.
enum ParticleDrawing {

    /// - Parameter fadeMargin: how near an edge a speck starts fading out, or
    ///   zero for no fade. The panel needs it, because a window that clips a
    ///   speck in half reads as a rendering fault rather than as something
    ///   flying away. A full-screen canvas does not: nothing is going to reach
    ///   the edge of a display inside half a second.
    static func draw(
        _ specks: [Particle],
        into context: inout GraphicsContext,
        size: CGSize,
        tints: ParticleTints,
        fadeMargin: CGFloat,
        at now: TimeInterval
    ) {
        // Most of the time there is no panel behind any of this, only whatever
        // the desktop happens to be. The same reason the chips carry shadows.
        context.addFilter(.shadow(color: .black.opacity(0.5), radius: 1.5))

        for speck in specks where speck.isAlive(at: now) {
            let point = speck.position(at: now)
            let alpha = speck.opacity(at: now) * edgeFade(point, in: size, margin: fadeMargin)
            guard alpha > 0.02 else { continue }

            var layer = context
            layer.opacity = alpha
            layer.translateBy(x: point.x, y: point.y)

            let colour = colour(for: speck, tints: tints)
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

    private static func colour(for speck: Particle, tints: ParticleTints) -> Color {
        let ladder = tints.ladder(for: speck.tint)
        guard !ladder.isEmpty else { return .white }
        let step = Int((speck.tintMix * Double(ladder.count - 1)).rounded())
        return ladder[min(ladder.count - 1, max(0, step))]
    }

    private static func edgeFade(_ point: CGPoint, in size: CGSize, margin: CGFloat) -> Double {
        guard margin > 0 else { return 1 }
        let distance = min(
            min(point.x, size.width - point.x),
            min(point.y, size.height - point.y)
        )
        return Double(max(0, min(margin, distance)) / margin)
    }
}
