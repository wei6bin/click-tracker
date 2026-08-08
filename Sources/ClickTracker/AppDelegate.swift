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
    /// Turns a shortcut chip into what the shortcut actually does.
    private let shortcuts: ShortcutResolver
    /// The same job for editors, where a command is a sequence rather than a
    /// chord and no menu knows anything about it.
    private let vim: VimNamer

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
        shortcuts = ShortcutResolver(settings: settings)
        vim = VimNamer(settings: settings)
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

        shortcuts.onResolve = { [weak self] id, action in
            self?.session.describe(id, as: action)
        }
        vim.onResolve = { [weak self] id, action in
            self?.session.describe(id, as: action)
        }
        monitor.onKeystroke = { [weak self] stroke in
            guard let self else { return }
            // An editor's keys and an app's menus are different languages, and
            // only one of them can be right about any given press.
            let isVim = vim.handles(stroke)
            let id = session.record(stroke, collapsing: !isVim)
            effects.noteKeystroke(stroke)
            overlay.noteActivity()

            if isVim {
                vim.read(stroke, id: id)
            } else {
                shortcuts.resolve(stroke, id: id)
            }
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

    func menuBarDidToggleVim(bundleID: String) {
        if settings.vimBundleIDs.contains(bundleID) {
            settings.vimBundleIDs.remove(bundleID)
        } else {
            settings.vimBundleIDs.insert(bundleID)
        }
        vim.forget()
    }

    func menuBarDidToggleNamesShortcuts() {
        settings.namesShortcuts.toggle()
        vim.forget()
        // The menus of whatever was frontmost a moment ago are no longer worth
        // holding on to if nobody is going to ask about them.
        shortcuts.forget()
    }

    func menuBarDidRequestReset() {
        session.reset()
        effects.reset()
        ripples.clear()
        shortcuts.forget()
        vim.forget()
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
