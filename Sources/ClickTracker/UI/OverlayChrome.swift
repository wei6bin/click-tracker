import Observation

/// Whether the overlay is currently showing itself rather than just its keys.
/// The panel's frame, border and idle hint are hidden until the pointer is over
/// it, so only the keystrokes float on screen the rest of the time.
@MainActor
@Observable
final class OverlayChrome {
    var isHovered = false
}
