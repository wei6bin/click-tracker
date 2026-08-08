import CoreGraphics

/// Turns a point on the desktop into a point inside a window covering one
/// display.
///
/// Two things make this worth pulling out of the window code. The vertical axis
/// flips - AppKit measures up from the bottom of the primary display, a drawing
/// canvas measures down from its own top edge - and a wrong flip puts every
/// ripple exactly as far from the pointer as the pointer is from the middle,
/// which looks plausible enough on one screen to be missed. And with more than
/// one display the point has to be assigned to a screen before it can be
/// converted at all.
enum ScreenPlacement {

    /// Which of `frames` the point belongs to, or the nearest one if it belongs
    /// to none.
    ///
    /// A click always happened somewhere, so this never comes back empty-handed
    /// for a non-empty list. The pointer can sit a hair outside every frame - on
    /// the top row of pixels, or in the gap between two displays that are not
    /// flush - and dropping those would mean the ripple silently failing at the
    /// edges of the screen rather than anywhere a test would look.
    static func index(of point: CGPoint, in frames: [CGRect]) -> Int? {
        guard !frames.isEmpty else { return nil }
        if let containing = frames.firstIndex(where: { $0.contains(point) }) { return containing }

        return frames.indices.min { distance(from: point, to: frames[$0]) < distance(from: point, to: frames[$1]) }
    }

    /// The point in the coordinates of a canvas filling `frame`, with the
    /// vertical axis flipped to run downward from the top.
    static func inside(_ frame: CGRect, of point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)
    }

    /// How far the point is from a rectangle, counting a point inside it as zero.
    private static func distance(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
        let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
        return dx * dx + dy * dy
    }
}
