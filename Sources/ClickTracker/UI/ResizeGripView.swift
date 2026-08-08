import AppKit

/// The corner grab handle for the borderless overlay.
///
/// It reports the pointer in absolute screen coordinates rather than a
/// translation. The window is being resized underneath the pointer, so any
/// view-relative measurement would feed its own changes back into itself.
final class ResizeGripView: NSView {

    var onBegin: ((NSPoint) -> Void)?
    var onDrag: ((NSPoint) -> Void)?
    var onEnd: (() -> Void)?

    private var trackingArea: NSTrackingArea?

    override func mouseDown(with event: NSEvent) {
        onBegin?(NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        onDrag?(NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        onEnd?()
    }

    // MARK: - Cursor

    // A tracking area rather than cursor rects: the overlay is a non-activating
    // panel, so it must show the right cursor while another app stays frontmost.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.4).setStroke()

        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        for offset in stride(from: 5.0, through: 13.0, by: 4.0) {
            path.move(to: NSPoint(x: bounds.maxX - offset, y: bounds.minY + 4))
            path.line(to: NSPoint(x: bounds.maxX - 4, y: bounds.minY + offset))
        }
        path.stroke()
    }
}
