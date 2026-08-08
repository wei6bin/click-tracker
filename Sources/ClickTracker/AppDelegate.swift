import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, MenuBarControllerDelegate {

    private let session = Session()
    private let settings = AppSettings()
    private let mask: MaskPolicy
    private let monitor: KeyMonitor
    /// Watched for the whole run, not just until the first grant: the permission
    /// can be revoked, or invalidated by a rebuild, at any point.
    private let trust = TrustState()
    /// What the overlay does beyond showing the key. Owned here rather than by
    /// the overlay because it is fed from the key monitor, which is too.
    private let effects: TypingEffects
    /// The rings drawn on the desktop where clicks land.
    private let ripples: ClickRippleController

    private var overlay: OverlayController!
    private var menuBar: MenuBarController!
    private var statsWindow: StatsWindowController!
    private var replayWindow: ReplayWindowController!
    private var permissionWindow: PermissionWindowController!

    override init() {
        let mask = MaskPolicy(settings: settings)
        self.mask = mask
        monitor = KeyMonitor(mask: mask)
        effects = TypingEffects(settings: settings)
        ripples = ClickRippleController(settings: settings)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay = OverlayController(session: session, settings: settings, trust: trust, effects: effects)
        statsWindow = StatsWindowController(session: session)
        replayWindow = ReplayWindowController(session: session, settings: settings)
        permissionWindow = PermissionWindowController()

        menuBar = MenuBarController(session: session, settings: settings, mask: mask)
        menuBar.delegate = self
        menuBar.updateTrustIndicator(isTrusted: trust.isTrusted)

        monitor.onKeystroke = { [weak self] stroke in
            guard let self else { return }
            session.record(stroke)
            effects.noteKeystroke(stroke)
            overlay.noteActivity()
        }
        monitor.onClick = { [weak self] click in
            self?.ripples.note(click)
        }

        trust.onChange = { [weak self] isTrusted in
            self?.trustDidChange(isTrusted)
        }
        trust.start()

        monitor.start()
        overlay.applySettings()

        guard !trust.isTrusted else { return }
        KeyMonitor.requestTrust()
        permissionWindow.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        trust.stop()
        monitor.stop()
    }

    private func trustDidChange(_ isTrusted: Bool) {
        menuBar.updateTrustIndicator(isTrusted: isTrusted)
        // The overlay carries the warning, so it has to stop hiding itself.
        overlay.applySettings()

        if isTrusted {
            permissionWindow.close()
            // The monitors were created while untrusted and stay deaf to key
            // presses; a fresh pair picks up the new permission.
            monitor.stop()
            monitor.start()
        } else {
            permissionWindow.show()
        }
    }

    // MARK: - MenuBarControllerDelegate

    func menuBarDidRequestStatistics() {
        statsWindow.show()
    }

    func menuBarDidRequestReplay() {
        replayWindow.show()
    }

    func menuBarDidToggleOverlayVisible() {
        settings.overlayVisible.toggle()
        overlay.applySettings()
    }

    func menuBarDidToggleClickThrough() {
        settings.clickThrough.toggle()
        overlay.applySettings()
    }

    func menuBarDidToggleHideWhenIdle() {
        settings.hideWhenIdle.toggle()
        overlay.applySettings()
    }

    func menuBarDidSelectEffectIntensity(_ intensity: EffectIntensity) {
        settings.effectIntensity = intensity
        overlay.applySettings()
    }

    func menuBarDidToggleClickRipples() {
        settings.showsClickRipples.toggle()
        ripples.applySettings()
    }

    func menuBarDidRequestReset() {
        session.reset()
        effects.reset()
        ripples.clear()
    }

    func menuBarDidRequestAccessibilitySettings() {
        KeyMonitor.openAccessibilitySettings()
    }

    func menuBarDidToggleBlocked(bundleID: String) {
        if settings.blockedBundleIDs.contains(bundleID) {
            settings.blockedBundleIDs.remove(bundleID)
        } else {
            settings.blockedBundleIDs.insert(bundleID)
        }
        mask.refresh()
    }
}
