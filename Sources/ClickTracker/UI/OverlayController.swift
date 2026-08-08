import AppKit
import SwiftUI

/// Owns the always-on-top overlay: a small translucent panel that sits at the
/// side of the screen by default, and that the user can drag anywhere and
/// resize from its bottom-right corner. Its frame is remembered across launches.
@MainActor
final class OverlayController {

    /// How long the last key stays on screen before the overlay goes quiet.
    private static let idleDelay: TimeInterval = 2.5
    /// Small enough to tuck away, large enough to still fit a chip and a row.
    private static let minSize = NSSize(width: 96, height: 90)
    private static let defaultSize = NSSize(width: 150, height: 340)
    /// Gap between the overlay and the screen edge it starts docked to.
    private static let edgeInset: CGFloat = 20

    /// How long the frame takes to fade in and out under the pointer.
    private static let chromeFade: TimeInterval = 0.18
    /// How solid the frame gets under the pointer. Deliberately short of opaque:
    /// the panel is meant to sit on the desktop rather than cover it, so hovering
    /// should show you the edges you can grab without hiding what is behind them.
    private static let chromeOpacity: CGFloat = 0.5

    private let session: Session
    private let settings: AppSettings
    private let trust: TrustState
    private let effects: TypingEffects
    private let panel: NSPanel
    private let grip = ResizeGripView()
    private let chrome = OverlayChrome()
    /// The panel's visible frame and blur. Invisible until hovered.
    private let background = NSVisualEffectView()

    private var idleTimer: Timer?
    /// The window frame and pointer offset captured when a resize drag started.
    private var resizeOrigin: (frame: NSRect, grabOffset: NSSize)?

    init(session: Session, settings: AppSettings, trust: TrustState, effects: TypingEffects) {
        self.session = session
        self.settings = settings
        self.trust = trust
        self.effects = effects

        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // A window shadow would trace the keys themselves while the frame is
        // hidden, which reads as grime on the desktop. The keys carry their own.
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        // Without this a background window gets no mouse-moved events, so the
        // hover tracking that reveals the frame would never fire.
        panel.acceptsMouseMovedEvents = true
        panel.minSize = Self.minSize

        panel.contentView = makeContentView()
        installGrip()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(frameChanged), name: NSWindow.didResizeNotification, object: panel)
        center.addObserver(self, selector: #selector(frameChanged), name: NSWindow.didMoveNotification, object: panel)
        center.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        panel.setFrame(Self.clamped(settings.overlayFrame ?? Self.defaultFrame()), display: false)
        applySettings()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Content

    /// The panel is a stack of three layers: the frame, which only shows itself
    /// under the pointer; the keys, which are always visible; and the resize
    /// grip. Keeping the frame a sibling of the content rather than its
    /// superview is what lets it fade out on its own.
    private func makeContentView() -> NSView {
        let container = HoverTrackingView()
        container.frame = NSRect(origin: .zero, size: Self.defaultSize)
        container.onHoverChange = { [weak self] hovered in
            MainActor.assumeIsolated { self?.setHovered(hovered) }
        }

        // Blurs the desktop rather than the window's own content, pinned to a
        // dark appearance so it reads the same over a light background.
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.appearance = NSAppearance(named: .vibrantDark)
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true
        background.layer?.borderWidth = 1
        background.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        background.alphaValue = 0
        background.frame = container.bounds
        background.autoresizingMask = [.width, .height]
        container.addSubview(background)

        let hosting = NSHostingView(rootView: OverlayView(
            session: session,
            chrome: chrome,
            trust: trust,
            effects: effects
        ))
        // Without this the hosting view pushes the content's ideal size onto the
        // window, so the panel would resize itself as chips came and went and
        // drift away from the size the user chose.
        hosting.sizingOptions = []
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)

        return container
    }

    private func setHovered(_ hovered: Bool) {
        // A locked panel does not answer the pointer at all. It also cannot see
        // the pointer leave - it ignores mouse events - so a hover taken while
        // locked would be one the panel could never put down again.
        guard !settings.clickThrough else { return }
        guard chrome.isHovered != hovered else { return }
        applyHover(hovered)

        // Reading the panel counts as using it. Clearing the keys out from
        // under someone scrolling back through them would be absurd, so the
        // countdown is suspended for as long as the pointer is over it.
        if hovered {
            idleTimer?.invalidate()
        } else {
            scheduleIdle()
        }
    }

    /// The visual half of hovering, without touching the idle countdown.
    private func applyHover(_ hovered: Bool) {
        chrome.isHovered = hovered
        updateGripVisibility()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.chromeFade
            background.animator().alphaValue = hovered ? Self.chromeOpacity : 0
        }
    }

    /// The grip belongs to the frame, so it comes and goes with it - and it is
    /// pointless when clicks pass straight through the panel.
    private func updateGripVisibility() {
        grip.isHidden = settings.clickThrough || !chrome.isHovered
    }

    private func installGrip() {
        guard let content = panel.contentView else { return }

        grip.frame = NSRect(x: content.bounds.maxX - 20, y: 0, width: 20, height: 20)
        grip.autoresizingMask = [.minXMargin, .maxYMargin]
        content.addSubview(grip)

        grip.onBegin = { [weak self] location in
            guard let self else { return }
            let frame = panel.frame
            resizeOrigin = (frame, NSSize(
                width: location.x - frame.maxX,
                height: location.y - frame.minY
            ))
        }
        grip.onDrag = { [weak self] location in self?.resize(cornerTo: location) }
        grip.onEnd = { [weak self] in
            self?.resizeOrigin = nil
            self?.saveFrame()
        }
    }

    /// Drags the bottom-right corner to the pointer, keeping the top-left pinned.
    private func resize(cornerTo location: NSPoint) {
        guard let origin = resizeOrigin else { return }

        let corner = NSPoint(x: location.x - origin.grabOffset.width, y: location.y - origin.grabOffset.height)
        var frame = origin.frame
        frame.size.width = max(Self.minSize.width, corner.x - origin.frame.minX)
        frame.size.height = max(Self.minSize.height, origin.frame.maxY - corner.y)
        frame.origin.y = origin.frame.maxY - frame.size.height
        panel.setFrame(frame, display: true)
    }

    // MARK: - Visibility

    /// Re-reads the user's overlay preferences and applies them to the window.
    func applySettings() {
        panel.ignoresMouseEvents = settings.clickThrough
        // Locking while the pointer is on the panel would otherwise leave the
        // frame showing with no way left to make it go away.
        if settings.clickThrough { applyHover(false) }
        updateGripVisibility()
        effects.settingsChanged()

        guard settings.overlayVisible else {
            idleTimer?.invalidate()
            hide()
            return
        }
        if hidesWhenIdle, session.recent.isEmpty {
            hide()
        } else {
            panel.orderFrontRegardless()
        }
    }

    /// Idle hiding is suspended while the permission is missing: the panel is
    /// carrying the explanation for why nothing is being tracked, and a warning
    /// that hides itself after two seconds is no warning at all.
    private var hidesWhenIdle: Bool {
        settings.hideWhenIdle && trust.isTrusted
    }

    /// Orders the panel out, dropping the hover state with it - a window that
    /// vanishes from under the pointer never gets its `mouseExited`. This uses
    /// `applyHover` rather than `setHovered`: the latter would start a fresh
    /// countdown, which is what got us here.
    private func hide() {
        panel.orderOut(nil)
        applyHover(false)
    }

    /// Called for every key press: wakes the overlay and restarts the idle countdown.
    func noteActivity() {
        // The countdown runs even when the overlay is hidden, so the tail of
        // recent presses does not go stale behind a toggled-off overlay. While
        // the pointer is on the panel there is no countdown to restart.
        if !chrome.isHovered { scheduleIdle() }

        guard settings.overlayVisible, !panel.isVisible else { return }
        panel.orderFrontRegardless()
    }

    private func scheduleIdle() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.goIdle() }
        }
    }

    private func goIdle() {
        session.clearRecent()
        guard hidesWhenIdle else { return }
        // Let the fade finish before the window disappears - and with the
        // effects on, the keys coming apart too. A window pulled out from under
        // that would cut the last of it off mid-air.
        idleTimer = Timer.scheduledTimer(withTimeInterval: settings.effectIntensity.settleDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }
    }

    // MARK: - Placement

    /// Docked to the right edge, vertically centred.
    private static func defaultFrame() -> NSRect {
        let bounds = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(
            x: bounds.maxX - defaultSize.width - edgeInset,
            y: bounds.midY - defaultSize.height / 2,
            width: defaultSize.width,
            height: defaultSize.height
        )
    }

    /// Keeps the overlay reachable when displays are added, removed or resized.
    private static func clamped(_ frame: NSRect) -> NSRect {
        var frame = frame
        frame.size.width = max(minSize.width, frame.width)
        frame.size.height = max(minSize.height, frame.height)

        // Anywhere it still overlaps a screen is fine - only a frame that has
        // been orphaned entirely gets pulled back.
        guard !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) else { return frame }

        var recovered = defaultFrame()
        recovered.size = frame.size
        return recovered
    }

    @objc private func frameChanged(_ notification: Notification) {
        saveFrame()
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        panel.setFrame(Self.clamped(panel.frame), display: true)
    }

    private func saveFrame() {
        settings.overlayFrame = panel.frame
    }
}
