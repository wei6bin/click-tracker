import XCTest
@testable import ClickTracker

@MainActor
final class ClickRipplesTests: XCTestCase {

    private let origin = CGPoint(x: 400, y: 300)

    private func click(_ button: ClickEvent.Button = .left, modifiers: String = "") -> ClickEvent {
        ClickEvent(button: button, location: .zero, modifiers: modifiers)
    }

    // MARK: - The ring

    func testNothingIsDrawnUntilSomethingIsClicked() {
        XCTAssertTrue(ClickRipples().isQuiet)
    }

    func testAClickOpensARing() {
        let ripples = ClickRipples()
        ripples.note(click(), at: origin)

        XCTAssertFalse(ripples.field.isEmpty)
        XCTAssertFalse(ripples.isQuiet)
    }

    /// The specks orbit the click, not the corner of the display. A ring built
    /// in the wrong coordinate space still looks like a ring, just not where
    /// anybody clicked.
    func testTheRingIsCentredOnTheClick() {
        let ripples = ClickRipples()
        ripples.note(click(), at: origin)

        for speck in ripples.field.particles {
            guard case .orbiting(let orbit) = speck.motion else { return XCTFail("a ring is made of orbits") }
            XCTAssertEqual(orbit.centre, origin)
        }
    }

    func testClearingTakesEverythingAway() {
        let ripples = ClickRipples()
        ripples.note(click(.right, modifiers: "⌘"), at: origin)
        ripples.clear()

        XCTAssertTrue(ripples.isQuiet)
        XCTAssertNil(ripples.badge)
    }

    // MARK: - The modifier badge

    /// A plain click needs no label. One that said "no modifiers" on every
    /// click would be noise on top of the thing it is annotating.
    func testAPlainClickCarriesNoLabel() {
        let ripples = ClickRipples()
        ripples.note(click(), at: origin)

        XCTAssertNil(ripples.badge)
    }

    /// A shift-click leaves the same mark as a click and means something else
    /// entirely, so the ring on its own would be misleading by omission.
    func testAModifierClickIsLabelled() {
        let ripples = ClickRipples()
        ripples.note(click(modifiers: "⇧⌘"), at: origin)

        XCTAssertEqual(ripples.badge?.text, "⇧⌘")
        XCTAssertEqual(ripples.badge?.origin, origin)
    }

    /// A plain click after a modified one has to put the label down again, or
    /// `⌘` would sit on screen over clicks that never held it.
    func testAPlainClickClearsAPreviousLabel() {
        let ripples = ClickRipples()
        ripples.note(click(modifiers: "⌘"), at: origin)
        ripples.note(click(), at: origin)

        XCTAssertNil(ripples.badge)
    }

    // MARK: - Badge fading

    private func badge(lifetime: TimeInterval = 1) -> ClickRipples.Badge {
        ClickRipples.Badge(text: "⌘", origin: .zero, birth: 0, lifetime: lifetime)
    }

    /// Held full for the first half of its life. A label that started fading at
    /// once would be hardest to read exactly when it is worth reading.
    func testTheLabelHoldsBeforeItFades() {
        XCTAssertEqual(badge().opacity(at: 0), 1)
        XCTAssertEqual(badge().opacity(at: 0.5), 1)
    }

    func testTheLabelIsHalfGoneThreeQuartersThrough() {
        XCTAssertEqual(badge().opacity(at: 0.75), 0.5, accuracy: 0.0001)
    }

    func testTheLabelIsGoneByTheEnd() {
        XCTAssertEqual(badge().opacity(at: 1), 0, accuracy: 0.0001)
        XCTAssertEqual(badge().opacity(at: 5), 0, accuracy: 0.0001)
    }

    func testTheLabelKnowsWhenItIsDone() {
        XCTAssertFalse(badge().isDead(at: 0.99))
        XCTAssertTrue(badge().isDead(at: 1))
    }
}
