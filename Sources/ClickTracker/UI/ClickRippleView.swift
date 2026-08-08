import SwiftUI

/// One display's worth of click rings, plus the modifiers held while clicking.
///
/// Full screen and entirely transparent apart from what it draws. Like the
/// panel's canvas it runs on one clock that stops itself the moment there is
/// nothing left in flight, which matters more here than there: this window sits
/// above everything else on the machine.
struct ClickRippleView: View {

    /// How far from the click the badge sits. Down and right is where the
    /// pointer's own arrow already is, so the label goes up and right of it.
    private static let badgeOffset = CGSize(width: 26, height: -22)
    /// Keeps the badge off the very edge of the display when a click lands there.
    private static let badgeInset: CGFloat = 40

    let ripples: ClickRipples
    let tints: ParticleTints

    var body: some View {
        // Read out here rather than inside the canvas so the dependency belongs
        // to the view, which is what brings SwiftUI back when a click lands.
        let specks = ripples.field.particles
        let badge = ripples.badge

        TimelineView(.animation(paused: specks.isEmpty && badge == nil)) { timeline in
            Canvas { context, size in
                let now = timeline.date.timeIntervalSinceReferenceDate
                ParticleDrawing.draw(
                    specks,
                    into: &context,
                    size: size,
                    tints: tints,
                    // No fade: the ring is gone inside a second, and nothing it
                    // throws gets anywhere near the edge of a display.
                    fadeMargin: 0,
                    at: now
                )
                if let badge { draw(badge, into: &context, size: size, at: now) }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }

    private func draw(_ badge: ClickRipples.Badge, into context: inout GraphicsContext, size: CGSize, at now: TimeInterval) {
        let alpha = badge.opacity(at: now)
        guard alpha > 0.02 else { return }

        let text = Text(badge.text)
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
        var resolved = context.resolve(text)
        resolved.shading = .color(.white)

        let measured = resolved.measure(in: size)
        let centre = place(badge.origin, label: measured, in: size)

        var layer = context
        layer.opacity = alpha

        // A pill behind it, for the same reason the chips carry shadows: there
        // is no panel here, only whatever happened to be on screen.
        let pill = CGRect(
            x: centre.x - measured.width / 2 - 10,
            y: centre.y - measured.height / 2 - 5,
            width: measured.width + 20,
            height: measured.height + 10
        )
        layer.fill(Path(roundedRect: pill, cornerRadius: pill.height / 2), with: .color(.black.opacity(0.62)))
        layer.draw(resolved, at: centre, anchor: .center)
    }

    /// Up and to the right of the click, pulled back inside the display when
    /// that would put it off the edge.
    private func place(_ origin: CGPoint, label: CGSize, in size: CGSize) -> CGPoint {
        let wanted = CGPoint(
            x: origin.x + Self.badgeOffset.width + label.width / 2,
            y: origin.y + Self.badgeOffset.height - label.height / 2
        )
        return CGPoint(
            x: min(max(wanted.x, Self.badgeInset), max(Self.badgeInset, size.width - Self.badgeInset)),
            y: min(max(wanted.y, Self.badgeInset), max(Self.badgeInset, size.height - Self.badgeInset))
        )
    }
}
