import AppKit

/// Reports when the pointer enters and leaves the overlay.
///
/// The overlay is invisible until it is hovered, so this is what makes it
/// findable at all. `activeAlways` matters: the app is an accessory that never
/// becomes frontmost, and the overlay still has to react while another app
/// holds focus.
final class HoverTrackingView: NSView {

    var onHoverChange: ((Bool) -> Void)?

    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChange?(false)
    }
}
