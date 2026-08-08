import AppKit
import SwiftUI

/// Draws clicks where they actually happen, on the desktop itself.
///
/// The overlay panel can say *that* you clicked. It cannot say *where*, and for
/// the thing this app is for - showing an audience what your hands are doing -
/// where is most of the answer. So a transparent, click-through window covers
/// each display and opens a ring at the pointer.
///
/// Three properties matter and each is easy to get wrong:
///
/// - **It must never take a click.** `ignoresMouseEvents` is what makes a
///   full-screen window above everything else harmless rather than a lid over
///   the machine.
/// - **It is only on screen while it has something to draw.** A permanently
///   ordered-in window at this level shows up in screen recordings, window
///   pickers and screenshots of other apps. It is ordered out the moment the
///   last speck dies.
/// - **One window per display.** A single window spanning several screens would
///   have to be as tall as the tallest and as wide as the union, which on
///   displays that are not aligned covers desktop that is not there.
@MainActor
final class ClickRippleController {

    /// One display: the window over it, what is being drawn on it, and where it
    /// is on the desktop.
    private struct Layer {
        let window: NSPanel
        let ripples: ClickRipples
        let frame: CGRect
    }

    private let settings: AppSettings
    private var layers: [Layer] = []
    /// Watches every layer at once, so the windows can be taken off screen as
    /// soon as the last of them falls quiet.
    private var idle: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// Opens a ring where the click landed.
    func note(_ click: ClickEvent) {
        guard settings.showsClickRipples else { return }
        rebuildIfNeeded()

        guard let index = ScreenPlacement.index(of: click.location, in: layers.map(\.frame)) else { return }
        let layer = layers[index]

        layer.ripples.note(click, at: ScreenPlacement.inside(layer.frame, of: click.location))
        layer.window.orderFrontRegardless()
        scheduleHide()
    }

    /// Re-reads the setting, clearing everything away if it has been turned off.
    func applySettings() {
        guard !settings.showsClickRipples else { return }
        clear()
    }

    func clear() {
        idle?.cancel()
        idle = nil
        for layer in layers {
            layer.ripples.clear()
            layer.window.orderOut(nil)
        }
    }

    // MARK: - Windows

    /// Windows are built the first time a click needs one, and rebuilt when the
    /// displays change. Building them at launch would put a full-screen window
    /// per display on the machine for a feature that might never be used.
    private func rebuildIfNeeded() {
        let frames = NSScreen.screens.map(\.frame)
        guard frames != layers.map(\.frame) else { return }

        for layer in layers { layer.window.orderOut(nil) }
        layers = frames.map(makeLayer)
    }

    private func makeLayer(for frame: CGRect) -> Layer {
        let ripples = ClickRipples()

        let window = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isFloatingPanel = true
        // Above the overlay panel, and above a full-screen app's own chrome:
        // a click that lands on something is worth drawing over that thing.
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        // The one property this whole feature depends on. Without it a
        // transparent window over the display swallows every click on the
        // machine, including the ones it is meant to be drawing.
        window.ignoresMouseEvents = true

        let hosting = NSHostingView(rootView: ClickRippleView(
            ripples: ripples,
            tints: settings.keyboardTheme.particleTints
        ))
        hosting.sizingOptions = []
        hosting.frame = CGRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.setFrame(frame, display: false)

        return Layer(window: window, ripples: ripples, frame: frame)
    }

    /// Takes the windows off screen once every layer has gone quiet.
    private func scheduleHide() {
        idle?.cancel()
        idle = Task { [weak self] in
            // One poll rather than a callback per layer. The interval is longer
            // than any ring lives, so this runs once per burst of clicking
            // rather than continuously.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, let self else { return }
                guard layers.allSatisfy(\.ripples.isQuiet) else { continue }
                for layer in layers { layer.window.orderOut(nil) }
                return
            }
        }
    }

    @objc private func screensChanged(_ notification: Notification) {
        // Rebuilt lazily on the next click rather than here: a display waking up
        // fires this, and there is nothing to draw at that moment anyway.
        clear()
        layers = []
    }
}
