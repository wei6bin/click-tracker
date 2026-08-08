import CoreGraphics
import Foundation

/// One drawn speck.
///
/// Its whole path is a closed form of how old it is, so the field can be drawn
/// at any moment without having been stepped through the moments before it.
/// That is what lets the canvas idle at zero redraws between bursts and still
/// pick up in exactly the right place when the next key lands - and it keeps
/// the drawing pass free of state to mutate, which is what a SwiftUI canvas
/// wants of it anyway.
struct Particle {

    enum Shape {
        /// A small rotating rectangle: a piece of something that came apart.
        case shard
        /// A round dot.
        case spark
    }

    /// Which ladder of colours the speck is drawn from.
    enum Tint {
        /// The user's chosen keyboard colour, for everything the keys throw.
        case theme
        /// Fixed sparking orange, for the ring a click opens. Deliberately not
        /// themed: the ring is a quotation, and it only reads as one in the
        /// colour it is quoting.
        case ember
    }

    /// How a speck gets from where it started to wherever it ends up. Three
    /// closed forms rather than one integrator: each is exact at any moment,
    /// which is the property the whole field is built on.
    enum Motion {
        /// Thrown, then left to a constant acceleration.
        case thrown(from: CGPoint, velocity: CGVector, acceleration: CGVector)
        /// Drawn toward a point, easing in so a collapse ends as a snap.
        case pulled(from: CGPoint, to: CGPoint)
        /// Carried around a circle that is itself opening out.
        case orbiting(Orbit)
    }

    struct Orbit {
        var centre: CGPoint
        var radius: CGFloat
        /// Points per second the ring opens out by.
        var growth: CGFloat
        var angle: Double
        /// Radians per second around the ring. Shared by every speck in a ring,
        /// so the whole thing turns as one piece rather than shimmering.
        var angularSpeed: Double
    }

    var motion: Motion
    var size: CGFloat
    var shape: Shape
    var tint: Tint
    /// Radians per second the speck itself turns at. Only shards show it.
    var spin: Double
    var rotation: Double
    /// Seconds since the reference date, matching what a `TimelineView` hands
    /// out. May be in the future: a ring draws itself around by staggering the
    /// births of the specks along it.
    var birth: TimeInterval
    var lifetime: TimeInterval
    /// How far along its colour ladder the speck sits, from 0 to 1.
    var tintMix: Double

    var death: TimeInterval { birth + lifetime }

    /// Where the speck begins. Handy for a ring, whose start is worked out
    /// rather than written down.
    var start: CGPoint { position(at: birth) }

    func isAlive(at now: TimeInterval) -> Bool {
        now >= birth && now < death
    }

    /// Past its lifetime, as opposed to merely not started yet. The two are
    /// different for a speck whose birth is still to come, and reaping the
    /// second kind would empty a ring before it had drawn itself.
    func isDead(at now: TimeInterval) -> Bool {
        now >= death
    }

    func progress(at now: TimeInterval) -> Double {
        min(1, max(0, (now - birth) / lifetime))
    }

    func position(at now: TimeInterval) -> CGPoint {
        let elapsed = now - birth

        switch motion {
        case .thrown(let from, let velocity, let acceleration):
            return CGPoint(
                x: from.x + velocity.dx * elapsed + acceleration.dx * elapsed * elapsed / 2,
                y: from.y + velocity.dy * elapsed + acceleration.dy * elapsed * elapsed / 2
            )

        case .pulled(let from, let to):
            // Cubed rather than linear: an implosion should start as a drift
            // and finish as a snap, or it reads as a slow slide rather than as
            // something being swallowed.
            let eased = pow(progress(at: now), 3)
            return CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased)

        case .orbiting(let orbit):
            let angle = orbit.angle + orbit.angularSpeed * elapsed
            let radius = orbit.radius + orbit.growth * CGFloat(max(0, elapsed))
            return CGPoint(
                x: orbit.centre.x + cos(angle) * radius,
                y: orbit.centre.y + sin(angle) * radius
            )
        }
    }

    func angle(at now: TimeInterval) -> Double {
        rotation + spin * (now - birth)
    }

    /// Rises over the first tenth of the life and falls away over the rest, so
    /// nothing snaps into existence at full strength or vanishes mid-flight.
    func opacity(at now: TimeInterval) -> Double {
        let progress = progress(at: now)
        return max(0, min(1, progress / 0.1) * (1 - pow(progress, 1.6)))
    }
}

/// Every speck currently in flight.
struct ParticleField {

    /// Ceiling on live specks. Flat-out typing with the largest bursts turned on
    /// tops out well under this; the cap is here so that a stuck key or a panel
    /// cleared all at once cannot pile work onto the compositor without limit.
    static let capacity = 260

    private(set) var particles: [Particle] = []

    var isEmpty: Bool { particles.isEmpty }

    /// When the last speck in flight dies, or `nil` if the field is empty.
    var quietsAt: TimeInterval? { particles.map(\.death).max() }

    mutating func emit(_ new: [Particle], at now: TimeInterval) {
        guard !new.isEmpty else { return }
        reap(at: now)
        particles.append(contentsOf: new)
        // Appended in birth order, so the oldest are the ones at the front.
        if particles.count > Self.capacity {
            particles.removeFirst(particles.count - Self.capacity)
        }
    }

    /// Drops what has already died - and only that. A speck whose birth is
    /// still ahead of it is not dead, it is queued, and reaping those would
    /// take a ring apart before it had finished drawing itself.
    mutating func reap(at now: TimeInterval) {
        particles.removeAll { $0.isDead(at: now) }
    }

    mutating func removeAll() {
        particles.removeAll()
    }
}

/// A small deterministic generator.
///
/// Bursts need scatter, and scatter drawn from `SystemRandomNumberGenerator`
/// cannot be pinned down in a test. This can, so the shape of a burst is
/// something the suite can actually hold still and check.
struct SplitMix64: RandomNumberGenerator {

    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The bursts this app knows how to throw.
///
/// All but one are built in the overlay panel's own coordinates and stay inside
/// it: the window clips hard at its edge, so a burst that flew past the border
/// would be guillotined rather than leave the frame. They are sized to travel
/// less far than the panel is small.
///
/// `ripple` is the exception, and is sized for a whole display. Its canvas is
/// the screen, so it has room the others do not.
enum ParticleBurst {

    /// A chip coming apart as it leaves: shards lifted up and out, so the tail
    /// of old keys dissolves into the fade at the top of the panel rather than
    /// blinking out of existence.
    static func disintegration<G: RandomNumberGenerator>(
        of frame: CGRect,
        at now: TimeInterval,
        scale: Double,
        using rng: inout G
    ) -> [Particle] {
        guard let count = count(14, scale: scale, frame: frame) else { return [] }

        return (0..<count).map { _ in
            Particle(
                motion: .thrown(
                    from: CGPoint(
                        x: .random(in: frame.minX...frame.maxX, using: &rng),
                        y: .random(in: frame.minY...frame.maxY, using: &rng)
                    ),
                    velocity: CGVector(
                        dx: .random(in: -24...24, using: &rng) * scale,
                        // Negative is up: the panel fills from the bottom, so
                        // the way out is the way the fade already is.
                        dy: .random(in: -62 ... -16, using: &rng) * scale
                    ),
                    acceleration: CGVector(dx: 0, dy: -20 * scale)
                ),
                size: .random(in: 1.5...3.2, using: &rng),
                shape: .shard,
                tint: .theme,
                spin: .random(in: -5.5...5.5, using: &rng),
                rotation: .random(in: 0...(2 * .pi), using: &rng),
                birth: now,
                lifetime: .random(in: 0.5...0.9, using: &rng),
                tintMix: .random(in: 0...0.55, using: &rng)
            )
        }
    }

    /// Sparks thrown clear of a key that just landed. They start on the chip's
    /// own edge and travel outward, so the glyph is never drawn over.
    static func impact<G: RandomNumberGenerator>(
        of frame: CGRect,
        at now: TimeInterval,
        scale: Double,
        using rng: inout G
    ) -> [Particle] {
        guard let count = count(9, scale: scale, frame: frame) else { return [] }
        let centre = CGPoint(x: frame.midX, y: frame.midY)

        return (0..<count).map { _ in
            let angle = Double.random(in: 0...(2 * .pi), using: &rng)
            let speed = Double.random(in: 60...130, using: &rng) * scale
            return Particle(
                motion: .thrown(
                    from: CGPoint(
                        x: centre.x + cos(angle) * frame.width / 2,
                        y: centre.y + sin(angle) * frame.height / 2
                    ),
                    velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    acceleration: CGVector(dx: 0, dy: 90 * scale)
                ),
                size: .random(in: 1.2...2.2, using: &rng),
                shape: .spark,
                tint: .theme,
                spin: 0,
                rotation: 0,
                birth: now,
                lifetime: .random(in: 0.22...0.42, using: &rng),
                tintMix: .random(in: 0.55...1, using: &rng)
            )
        }
    }

    /// The reverse of a burst: specks gathered off a ring and pulled into the
    /// key, for a delete. What backspace does to text, drawn.
    static func implosion<G: RandomNumberGenerator>(
        into frame: CGRect,
        at now: TimeInterval,
        scale: Double,
        using rng: inout G
    ) -> [Particle] {
        guard let count = count(13, scale: scale, frame: frame) else { return [] }
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        let radius = max(frame.width, frame.height) * 0.7 + 14 * scale

        return (0..<count).map { index in
            // Spread evenly around the ring and then nudged, so the collapse
            // closes from every side at once rather than from a random clump.
            let angle = Double(index) / Double(count) * 2 * .pi
                + Double.random(in: -0.25...0.25, using: &rng)
            let reach = radius * Double.random(in: 0.75...1.15, using: &rng)
            return Particle(
                motion: .pulled(
                    from: CGPoint(x: centre.x + cos(angle) * reach, y: centre.y + sin(angle) * reach),
                    to: centre
                ),
                size: .random(in: 1.4...2.6, using: &rng),
                shape: .spark,
                tint: .theme,
                spin: 0,
                rotation: 0,
                birth: now,
                lifetime: .random(in: 0.28...0.46, using: &rng),
                tintMix: .random(in: 0.6...1, using: &rng)
            )
        }
    }

    /// The ring a click opens: sparks caught on a circle that turns as it widens
    /// and then goes out. A portal, in the one place this app has to draw
    /// something that is not a key.
    ///
    /// Three things make it read as a ring rather than as a burst. The specks
    /// share one angular speed, so the whole circle turns as one piece. They
    /// are spaced evenly around it rather than scattered. And their births are
    /// staggered around the circumference, so the ring draws itself into
    /// existence instead of appearing whole.
    static func portal<G: RandomNumberGenerator>(
        around frame: CGRect,
        at now: TimeInterval,
        scale: Double,
        using rng: inout G
    ) -> [Particle] {
        guard let count = count(22, scale: scale, frame: frame) else { return [] }

        return ring(
            centre: CGPoint(x: frame.midX, y: frame.midY),
            radius: max(frame.width, frame.height) * 0.5 + 5,
            growth: 30 * scale,
            count: count,
            angularSpeed: 4.4...5.6,
            size: 1.3...2.4,
            lifetime: 0.42...0.62,
            sweep: 0.14 * scale,
            at: now,
            using: &rng
        )
    }

    /// The same ring, opened on the desktop where the pointer actually is.
    ///
    /// This is the portal's reason for existing. Drawn around a chip it says a
    /// click happened, which the chip already said; drawn at the pointer it says
    /// *where*, which nothing else in the app can. It is sized for a whole
    /// display rather than a panel two inches across - far wider, a little
    /// slower, and with specks big enough to survive being watched over a video
    /// call.
    ///
    /// The right button opens a wider, slower ring. Two buttons that drew the
    /// same mark would be worse than one, because the viewer would learn to
    /// trust a distinction that was not there.
    static func ripple<G: RandomNumberGenerator>(
        at centre: CGPoint,
        button: ClickEvent.Button,
        at now: TimeInterval,
        using rng: inout G
    ) -> [Particle] {
        switch button {
        case .left:
            return ring(
                centre: centre,
                radius: 12,
                growth: 150,
                count: 30,
                angularSpeed: 3.2...4,
                size: 2...3.6,
                lifetime: 0.5...0.72,
                sweep: 0.1,
                at: now,
                using: &rng
            )

        case .right:
            return ring(
                centre: centre,
                radius: 16,
                growth: 190,
                count: 34,
                angularSpeed: 2.4...3,
                size: 2.2...3.9,
                lifetime: 0.62...0.85,
                sweep: 0.13,
                at: now,
                using: &rng
            )
        }
    }

    /// Sparks caught on a circle that turns as it widens and then goes out.
    ///
    /// Three things make it read as a ring rather than as a burst. The specks
    /// share one angular speed, drawn once here rather than per speck, so the
    /// whole circle turns as one piece instead of shimmering. They are spaced
    /// evenly around it rather than scattered. And their births are staggered
    /// around the circumference, so the ring draws itself into existence.
    private static func ring<G: RandomNumberGenerator>(
        centre: CGPoint,
        radius: CGFloat,
        growth: CGFloat,
        count: Int,
        angularSpeed: ClosedRange<Double>,
        size: ClosedRange<CGFloat>,
        lifetime: ClosedRange<TimeInterval>,
        sweep: TimeInterval,
        at now: TimeInterval,
        using rng: inout G
    ) -> [Particle] {
        guard count > 0 else { return [] }
        // One direction, one speed, for every speck on the ring.
        let speed = Double.random(in: angularSpeed, using: &rng)

        return (0..<count).map { index in
            let place = Double(index) / Double(count)
            return Particle(
                motion: .orbiting(Particle.Orbit(
                    centre: centre,
                    radius: radius,
                    growth: growth,
                    angle: place * 2 * .pi + Double.random(in: -0.05...0.05, using: &rng),
                    angularSpeed: speed
                )),
                size: .random(in: size, using: &rng),
                shape: .spark,
                tint: .ember,
                spin: 0,
                rotation: 0,
                // Staggered around the circumference: the ring is struck into
                // existence rather than switched on.
                birth: now + place * sweep,
                lifetime: .random(in: lifetime, using: &rng),
                tintMix: .random(in: 0.45...1, using: &rng)
            )
        }
    }

    /// How many specks a burst gets, or `nil` when there is nothing to burst
    /// from - an empty frame has no interior to pick points out of, and asking
    /// for a random value in an empty range is a crash rather than a shrug.
    private static func count(_ base: Int, scale: Double, frame: CGRect) -> Int? {
        guard frame.width > 0, frame.height > 0, scale > 0 else { return nil }
        let count = Int((Double(base) * scale).rounded())
        return count > 0 ? count : nil
    }
}
