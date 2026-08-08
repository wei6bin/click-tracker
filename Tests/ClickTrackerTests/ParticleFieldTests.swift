import XCTest
@testable import ClickTracker

final class ParticleFieldTests: XCTestCase {

    private let chip = CGRect(x: 40, y: 200, width: 34, height: 24)

    private func speck(
        birth: TimeInterval = 0,
        lifetime: TimeInterval = 1,
        motion: Particle.Motion = .thrown(from: .zero, velocity: .zero, acceleration: .zero)
    ) -> Particle {
        Particle(
            motion: motion,
            size: 2,
            shape: .spark,
            tint: .theme,
            spin: 0,
            rotation: 0,
            birth: birth,
            lifetime: lifetime,
            tintMix: 0
        )
    }

    // MARK: - Motion

    /// The whole point of the closed form: drawing at any moment has to give the
    /// same answer as drawing at every moment leading up to it, because the
    /// canvas skips all the moments it is asleep for.
    func testPositionIsAFunctionOfTimeAlone() {
        let thrown = speck(motion: .thrown(
            from: .zero,
            velocity: CGVector(dx: 10, dy: -20),
            acceleration: CGVector(dx: 0, dy: 8)
        ))

        XCTAssertEqual(thrown.position(at: 0).x, 0, accuracy: 0.0001)
        XCTAssertEqual(thrown.position(at: 0.5).x, 5, accuracy: 0.0001)
        // -20 * 0.5 + 8 * 0.25 / 2
        XCTAssertEqual(thrown.position(at: 0.5).y, -9, accuracy: 0.0001)
    }

    func testAPulledSpeckLandsOnWhatItWasPulledTo() {
        let pulled = speck(motion: .pulled(from: .zero, to: CGPoint(x: 100, y: 50)))

        XCTAssertEqual(pulled.position(at: 0), CGPoint(x: 0, y: 0))
        XCTAssertEqual(pulled.position(at: 1).x, 100, accuracy: 0.0001)
        XCTAssertEqual(pulled.position(at: 1).y, 50, accuracy: 0.0001)
    }

    /// An implosion that closed at a constant rate would read as a slide. Most
    /// of the distance has to be covered at the end.
    func testAnImplosionAcceleratesInward() {
        let pulled = speck(motion: .pulled(from: .zero, to: CGPoint(x: 100, y: 0)))

        XCTAssertLessThan(pulled.position(at: 0.5).x, 20)
        XCTAssertGreaterThan(pulled.position(at: 0.9).x, 70)
    }

    /// A ring turns and widens at once. Both have to be true at every moment,
    /// or it reads as a burst that happens to be round.
    func testAnOrbitingSpeckTurnsAndWidens() {
        let centre = CGPoint(x: 50, y: 50)
        let ringed = speck(motion: .orbiting(Particle.Orbit(
            centre: centre,
            radius: 10,
            growth: 20,
            angle: 0,
            angularSpeed: .pi
        )))

        XCTAssertEqual(ringed.position(at: 0).x, 60, accuracy: 0.0001)
        XCTAssertEqual(ringed.position(at: 0).y, 50, accuracy: 0.0001)

        // Half a second at π radians a second is a quarter turn, by which point
        // the ring has opened out from ten to twenty.
        XCTAssertEqual(ringed.position(at: 0.5).x, 50, accuracy: 0.0001)
        XCTAssertEqual(ringed.position(at: 0.5).y, 70, accuracy: 0.0001)
        XCTAssertEqual(distance(ringed.position(at: 0.5), centre), 20, accuracy: 0.0001)

        // A full second is a half turn, and thirty out.
        XCTAssertEqual(ringed.position(at: 1).x, 20, accuracy: 0.0001)
        XCTAssertGreaterThan(
            distance(ringed.position(at: 0.9), centre),
            distance(ringed.position(at: 0.4), centre)
        )
    }

    func testASpeckIsAliveOnlyWithinItsLifetime() {
        let brief = speck(birth: 10, lifetime: 0.5)

        XCTAssertFalse(brief.isAlive(at: 9.9))
        XCTAssertTrue(brief.isAlive(at: 10))
        XCTAssertTrue(brief.isAlive(at: 10.4))
        XCTAssertFalse(brief.isAlive(at: 10.5))
    }

    /// Nothing may snap into existence at full strength or vanish mid-flight.
    func testOpacityRisesThenFallsToNothing() {
        let fading = speck(lifetime: 1)

        XCTAssertEqual(fading.opacity(at: 0), 0, accuracy: 0.0001)
        XCTAssertGreaterThan(fading.opacity(at: 0.1), 0.8)
        XCTAssertEqual(fading.opacity(at: 1), 0, accuracy: 0.0001)
        XCTAssertLessThan(fading.opacity(at: 0.9), fading.opacity(at: 0.3))
    }

    // MARK: - The field

    /// A ring draws itself by staggering births around its circumference, so a
    /// speck whose turn has not come is queued rather than dead - and the two
    /// must not be confused, or the field would reap half a ring before it
    /// existed.
    func testASpeckWaitingItsTurnIsNotDead() {
        let queued = speck(birth: 5, lifetime: 0.5)

        XCTAssertFalse(queued.isAlive(at: 4))
        XCTAssertFalse(queued.isDead(at: 4))
        XCTAssertTrue(queued.isDead(at: 5.5))
    }

    func testEmittingKeepsSpecksWhoseTurnHasNotCome() {
        var field = ParticleField()
        field.emit([speck(birth: 1, lifetime: 0.5)], at: 0)

        field.emit([speck(birth: 0, lifetime: 0.5)], at: 0)

        XCTAssertEqual(field.particles.count, 2)
    }

    func testEmittingReapsWhatHasAlreadyDied() {
        var field = ParticleField()
        field.emit([speck(birth: 0, lifetime: 0.5)], at: 0)
        XCTAssertEqual(field.particles.count, 1)

        field.emit([speck(birth: 1, lifetime: 0.5)], at: 1)

        XCTAssertEqual(field.particles.count, 1)
        XCTAssertEqual(field.particles[0].birth, 1)
    }

    /// A stuck key, or a full panel cleared at once, must not be able to pile
    /// work onto the compositor without limit.
    func testTheFieldIsCapped() {
        var field = ParticleField()
        let batch = (0..<200).map { _ in speck(lifetime: 100) }

        field.emit(batch, at: 0)
        field.emit(batch, at: 0)

        XCTAssertEqual(field.particles.count, ParticleField.capacity)
    }

    /// The canvas stops its clock on an empty field, so knowing when the last
    /// speck dies is what lets the panel go back to costing nothing.
    func testTheFieldReportsWhenItGoesQuiet() {
        var field = ParticleField()
        XCTAssertNil(field.quietsAt)

        field.emit([speck(birth: 0, lifetime: 0.4), speck(birth: 0, lifetime: 0.9)], at: 0)

        XCTAssertEqual(field.quietsAt, 0.9)
    }

    func testReapingEmptiesTheField() {
        var field = ParticleField()
        field.emit([speck(birth: 0, lifetime: 0.5)], at: 0)

        field.reap(at: 5)

        XCTAssertTrue(field.isEmpty)
    }

    // MARK: - Bursts

    func testEveryBurstStaysInsideItsOwnLifetime() {
        var rng = SplitMix64(seed: 1)
        let bursts = [
            ParticleBurst.disintegration(of: chip, at: 0, scale: 1, using: &rng),
            ParticleBurst.impact(of: chip, at: 0, scale: 1, using: &rng),
            ParticleBurst.implosion(into: chip, at: 0, scale: 1, using: &rng),
            ParticleBurst.portal(around: chip, at: 0, scale: 1, using: &rng),
        ]

        for burst in bursts {
            XCTAssertFalse(burst.isEmpty)
            XCTAssertTrue(burst.allSatisfy { $0.lifetime > 0 && $0.lifetime < 1 })
        }
    }

    /// The turn of the intensity dial: fewer specks, thrown less far.
    func testALowerIntensityThrowsLess() {
        var rng = SplitMix64(seed: 2)
        let full = ParticleBurst.disintegration(of: chip, at: 0, scale: 1, using: &rng)
        var quiet = SplitMix64(seed: 2)
        let subtle = ParticleBurst.disintegration(of: chip, at: 0, scale: 0.5, using: &quiet)

        XCTAssertLessThan(subtle.count, full.count)
        XCTAssertLessThan(speed(of: subtle), speed(of: full))
    }

    func testNothingIsThrownWhenTheEffectsAreOff() {
        var rng = SplitMix64(seed: 3)

        XCTAssertTrue(ParticleBurst.disintegration(of: chip, at: 0, scale: 0, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.impact(of: chip, at: 0, scale: 0, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.implosion(into: chip, at: 0, scale: 0, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.portal(around: chip, at: 0, scale: 0, using: &rng).isEmpty)
    }

    /// A chip with no area has no interior to pick points out of, and asking for
    /// a random value in an empty range is a crash rather than a shrug.
    func testAnEmptyChipThrowsNothingRatherThanCrashing() {
        var rng = SplitMix64(seed: 4)
        let empty = CGRect(x: 10, y: 10, width: 0, height: 0)

        XCTAssertTrue(ParticleBurst.disintegration(of: empty, at: 0, scale: 1, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.impact(of: empty, at: 0, scale: 1, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.implosion(into: empty, at: 0, scale: 1, using: &rng).isEmpty)
        XCTAssertTrue(ParticleBurst.portal(around: empty, at: 0, scale: 1, using: &rng).isEmpty)
    }

    // MARK: - The portal

    /// Three things make a ring read as a ring rather than as a round burst:
    /// one shared direction of spin, even spacing, and a circumference that
    /// draws itself rather than appearing whole.
    func testThePortalTurnsAsOnePiece() {
        var rng = SplitMix64(seed: 8)
        let ring = ParticleBurst.portal(around: chip, at: 0, scale: 1, using: &rng)

        let speeds = ring.compactMap { speck -> Double? in
            guard case .orbiting(let orbit) = speck.motion else { return nil }
            return orbit.angularSpeed
        }

        XCTAssertEqual(speeds.count, ring.count)
        XCTAssertEqual(Set(speeds).count, 1, "every speck on the ring must turn at the same rate")
    }

    func testThePortalDrawsItselfAround() {
        var rng = SplitMix64(seed: 9)
        let ring = ParticleBurst.portal(around: chip, at: 100, scale: 1, using: &rng)
        let births = ring.map(\.birth)

        XCTAssertEqual(births.min(), 100)
        XCTAssertGreaterThan(births.max()!, 100)
        // Struck into existence quickly enough to still read as one ring.
        XCTAssertLessThan(births.max()! - 100, 0.2)
    }

    func testThePortalOpensOutAroundTheKey() {
        var rng = SplitMix64(seed: 10)
        let centre = CGPoint(x: chip.midX, y: chip.midY)
        let ring = ParticleBurst.portal(around: chip, at: 0, scale: 1, using: &rng)

        for speck in ring {
            XCTAssertEqual(distance(speck.start, centre), max(chip.width, chip.height) / 2 + 5, accuracy: 0.5)
            XCTAssertGreaterThan(
                distance(speck.position(at: speck.death), centre),
                distance(speck.start, centre)
            )
        }
    }

    /// A portal borrows nothing from the user's chosen colour: the ring is a
    /// quotation and only reads as one in the colour it is quoting.
    func testThePortalIgnoresTheTheme() {
        var rng = SplitMix64(seed: 11)
        let ring = ParticleBurst.portal(around: chip, at: 0, scale: 1, using: &rng)

        XCTAssertTrue(ring.allSatisfy { $0.tint == .ember })
    }

    func testEverythingTheKeysThrowFollowsTheTheme() {
        var rng = SplitMix64(seed: 12)
        let fromKeys = ParticleBurst.disintegration(of: chip, at: 0, scale: 1, using: &rng)
            + ParticleBurst.impact(of: chip, at: 0, scale: 1, using: &rng)
            + ParticleBurst.implosion(into: chip, at: 0, scale: 1, using: &rng)

        XCTAssertTrue(fromKeys.allSatisfy { $0.tint == .theme })
    }

    /// Keys leaving have to go up, into the fade at the top of the panel. Down
    /// is where the keys still being read are.
    func testDisintegrationLiftsAwayFromTheKeys() {
        var rng = SplitMix64(seed: 5)
        let burst = ParticleBurst.disintegration(of: chip, at: 0, scale: 1, using: &rng)

        XCTAssertTrue(burst.allSatisfy { velocity(of: $0).dy < 0 })
        XCTAssertTrue(burst.allSatisfy { $0.position(at: $0.lifetime).y < $0.start.y })
    }

    /// Sparks start on the chip's own edge and travel outward, so a key being
    /// read is never drawn over.
    func testImpactSparksStartClearOfTheGlyphAndLeave() {
        var rng = SplitMix64(seed: 6)
        let centre = CGPoint(x: chip.midX, y: chip.midY)
        let burst = ParticleBurst.impact(of: chip, at: 0, scale: 1, using: &rng)

        for spark in burst {
            // On the chip's own ellipse, so never over the glyph.
            let x = (spark.start.x - centre.x) / (chip.width / 2)
            let y = (spark.start.y - centre.y) / (chip.height / 2)
            XCTAssertEqual(x * x + y * y, 1, accuracy: 0.0001)

            XCTAssertGreaterThan(
                distance(spark.position(at: 0.1), centre),
                distance(spark.start, centre)
            )
        }
    }

    func testAnImplosionClosesOnTheKey() {
        var rng = SplitMix64(seed: 7)
        let centre = CGPoint(x: chip.midX, y: chip.midY)
        let burst = ParticleBurst.implosion(into: chip, at: 0, scale: 1, using: &rng)

        for speck in burst {
            XCTAssertGreaterThan(distance(speck.start, centre), chip.height / 2)
            XCTAssertEqual(distance(speck.position(at: speck.lifetime), centre), 0, accuracy: 0.0001)
        }
    }

    /// Scatter has to be reproducible, or none of the above could be checked.
    func testTheGeneratorIsDeterministic() {
        var first = SplitMix64(seed: 99)
        var second = SplitMix64(seed: 99)

        XCTAssertEqual(
            ParticleBurst.impact(of: chip, at: 0, scale: 1, using: &first).map(\.start),
            ParticleBurst.impact(of: chip, at: 0, scale: 1, using: &second).map(\.start)
        )
    }

    // MARK: - The ripple on the desktop

    private func orbits(of burst: [Particle]) -> [Particle.Orbit] {
        burst.compactMap { speck in
            guard case .orbiting(let orbit) = speck.motion else { return nil }
            return orbit
        }
    }

    func testARippleIsARingAroundTheClick() {
        var rng = SplitMix64(seed: 7)
        let point = CGPoint(x: 640, y: 480)
        let burst = ParticleBurst.ripple(at: point, button: .left, at: 0, using: &rng)

        XCTAssertEqual(orbits(of: burst).count, burst.count)
        XCTAssertTrue(orbits(of: burst).allSatisfy { $0.centre == point })
    }

    /// Every speck shares one angular speed, which is what makes the thing read
    /// as a ring turning rather than as a cloud shimmering.
    func testARippleTurnsAsOnePiece() {
        var rng = SplitMix64(seed: 8)
        let speeds = Set(orbits(of: ParticleBurst.ripple(at: .zero, button: .left, at: 0, using: &rng)).map(\.angularSpeed))

        XCTAssertEqual(speeds.count, 1)
    }

    /// The ripple is drawn on a whole display, not in a panel two inches
    /// across, so it has to travel far enough to be seen from across a room.
    func testARippleOpensWiderThanThePanelPortalEverCould() {
        var rng = SplitMix64(seed: 9)
        let chip = CGRect(x: 0, y: 0, width: 30, height: 24)
        let portal = orbits(of: ParticleBurst.portal(around: chip, at: 0, scale: 1, using: &rng))
        let ripple = orbits(of: ParticleBurst.ripple(at: .zero, button: .left, at: 0, using: &rng))

        XCTAssertGreaterThan(ripple[0].growth, portal[0].growth * 4)
    }

    /// Two buttons that drew the same mark would be worse than one: the viewer
    /// would learn to trust a distinction that was not there.
    func testTheRightButtonOpensAWiderSlowerRing() {
        var rng = SplitMix64(seed: 10)
        let left = orbits(of: ParticleBurst.ripple(at: .zero, button: .left, at: 0, using: &rng))
        let right = orbits(of: ParticleBurst.ripple(at: .zero, button: .right, at: 0, using: &rng))

        XCTAssertGreaterThan(right[0].radius, left[0].radius)
        XCTAssertGreaterThan(right[0].growth, left[0].growth)
        XCTAssertLessThan(right[0].angularSpeed, left[0].angularSpeed)
    }

    /// Births staggered around the circumference, so the ring strikes itself
    /// into existence rather than switching on whole.
    func testARippleDrawsItselfAround() {
        var rng = SplitMix64(seed: 11)
        let burst = ParticleBurst.ripple(at: .zero, button: .left, at: 500, using: &rng)

        XCTAssertEqual(burst.first?.birth, 500)
        XCTAssertGreaterThan(burst.last!.birth, 500)
    }

    /// Fixed ember, never the user's theme: the ring is a quotation, and it
    /// only reads as one in the colour it is quoting.
    func testARippleIgnoresTheTheme() {
        var rng = SplitMix64(seed: 12)
        let burst = ParticleBurst.ripple(at: .zero, button: .right, at: 0, using: &rng)

        XCTAssertTrue(burst.allSatisfy { $0.tint == .ember })
    }

    // MARK: - Helpers

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private func velocity(of speck: Particle) -> CGVector {
        guard case .thrown(_, let velocity, _) = speck.motion else { return .zero }
        return velocity
    }

    private func speed(of burst: [Particle]) -> CGFloat {
        burst.reduce(0) { total, speck in
            let velocity = velocity(of: speck)
            return total + hypot(velocity.dx, velocity.dy)
        } / CGFloat(burst.count)
    }
}
