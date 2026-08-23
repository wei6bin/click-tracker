import AppKit
import ServiceManagement

@MainActor
protocol MenuBarControllerDelegate: AnyObject {
    func menuBarDidRequestStatistics()
    func menuBarDidRequestReplay()
    func menuBarDidToggleOverlayVisible()
    func menuBarDidToggleClickThrough()
    func menuBarDidToggleHideWhenIdle()
    func menuBarDidSelectEffectIntensity(_ intensity: EffectIntensity)
    func menuBarDidToggleClickRipples()
    func menuBarDidToggleNamesShortcuts()
    func menuBarDidToggleVim(bundleID: String)
    func menuBarDidRequestReset()
    func menuBarDidRequestAccessibilitySettings()
    func menuBarDidToggleBlocked(bundleID: String)
}

/// The menu bar item and its menu - the app's only permanent control surface.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {

    weak var delegate: MenuBarControllerDelegate?

    private let session: Session
    private let settings: AppSettings
    private let mask: MaskPolicy
    private let statusItem: NSStatusItem
    private let menu = NSMenu()

    init(session: Session, settings: AppSettings, mask: MaskPolicy) {
        self.session = session
        self.settings = settings
        self.mask = mask
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        menu.delegate = self
        menu.autoenablesItems = false // enablement is decided in menuNeedsUpdate
        statusItem.menu = menu
        updateTrustIndicator(isTrusted: KeyMonitor.isTrusted)
    }

    /// Badges the menu bar icon while key presses are not being seen. The menu
    /// itself is rebuilt on every open, so it needs no such nudging - this is
    /// the only part of the app that is on screen at all times.
    func updateTrustIndicator(isTrusted: Bool) {
        let symbol = isTrusted ? Self.icon : Self.warningIcon
        let description = isTrusted ? "ClickTracker" : "ClickTracker, keyboard access is off"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
            // Not every SF Symbol exists on every macOS version, and a blank
            // menu bar item would be worse than an unbadged one.
            ?? NSImage(systemSymbolName: Self.icon, accessibilityDescription: description)
        statusItem.button?.toolTip = isTrusted ? "ClickTracker" : "ClickTracker - keyboard access is off"
    }

    private static let icon = "keyboard"
    private static let warningIcon = "keyboard.badge.exclamationmark"

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // The frontmost app is whatever was in front before the menu opened, so
        // this reports the state the user is asking about.
        mask.refresh()

        let summary = NSMenuItem(title: summaryTitle, action: nil, keyEquivalent: "")
        summary.isEnabled = false
        menu.addItem(summary)

        menu.addItem(.separator())
        menu.addItem(item("Key Statistics…", #selector(showStatistics), key: "s"))
        menu.addItem(item("Replay…", #selector(showReplay), key: "r"))

        menu.addItem(.separator())
        menu.addItem(item("Show Overlay", #selector(toggleOverlay), checked: settings.overlayVisible))
        menu.addItem(item(
            "Click Through Overlay",
            #selector(toggleClickThrough),
            checked: settings.clickThrough,
            enabled: settings.overlayVisible
        ))
        menu.addItem(item(
            "Hide Overlay When Idle",
            #selector(toggleHideWhenIdle),
            checked: settings.hideWhenIdle,
            enabled: settings.overlayVisible
        ))

        let effects = NSMenuItem(title: "Typing Effects", action: nil, keyEquivalent: "")
        effects.submenu = effectsMenu()
        effects.isEnabled = settings.overlayVisible
        menu.addItem(effects)

        // Not under Typing Effects, and not gated on the overlay being shown:
        // this draws on the desktop rather than in the panel, and is worth
        // having on its own with the panel switched off entirely.
        menu.addItem(item("Show Clicks on Screen", #selector(toggleClickRipples), checked: settings.showsClickRipples))

        let naming = item("Name Shortcuts", #selector(toggleNamesShortcuts), checked: settings.namesShortcuts)
        naming.toolTip = "Label a shortcut chip with what it does in the app it was pressed in, read from that app's menus"
        menu.addItem(naming)

        menu.addItem(.separator())
        let vim = NSMenuItem(title: "Vim Keys", action: nil, keyEquivalent: "")
        vim.submenu = vimMenu()
        vim.isEnabled = settings.namesShortcuts
        menu.addItem(vim)

        menu.addItem(.separator())
        let neverTrack = NSMenuItem(title: "Never Track", action: nil, keyEquivalent: "")
        neverTrack.submenu = blocklistMenu()
        menu.addItem(neverTrack)

        menu.addItem(.separator())
        menu.addItem(item("Reset Counts", #selector(reset), enabled: session.totalPresses > 0))

        if LaunchAtLogin.isSupported {
            menu.addItem(item("Launch at Login", #selector(toggleLaunchAtLogin), checked: LaunchAtLogin.isEnabled))
        }

        if !KeyMonitor.isTrusted {
            menu.addItem(.separator())
            menu.addItem(item("Grant Accessibility Access…", #selector(openAccessibilitySettings)))
        }

        menu.addItem(.separator())
        menu.addItem(item("Quit ClickTracker", #selector(quit), key: "q"))
    }

    private var summaryTitle: String {
        // Naming what still works is what makes the state legible: clicks and
        // modifiers coming through is exactly why the gap looks like a bug.
        guard KeyMonitor.isTrusted else { return "Keyboard access off - only clicks tracked" }

        // Why the overlay is showing `x` rather than letters, said in the one
        // place that is always reachable.
        switch mask.reason {
        case .secureInput: return "Input hidden - password field"
        case .passwordPrompt: return "Input hidden - password prompt"
        case .blockedApp(let name): return "Input hidden - \(name) is never tracked"
        case nil: break
        }

        let presses = session.totalPresses
        return presses == 1 ? "1 key press this session" : "\(presses.formatted()) key presses this session"
    }

    /// How much the overlay reacts to being typed at: nothing, a little, or the
    /// lot. One list rather than a switch per effect - they are one idea, and
    /// splitting them would ask the user to assemble it themselves.
    private func effectsMenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        for intensity in EffectIntensity.allCases {
            let entry = item(
                intensity.name,
                #selector(selectEffectIntensity(_:)),
                checked: settings.effectIntensity == intensity,
                enabled: settings.overlayVisible
            )
            entry.representedObject = intensity.rawValue
            submenu.addItem(entry)
        }
        return submenu
    }

    /// One checkable item per app. Ticking one means nothing typed there is
    /// recorded, in any form.
    private func blocklistMenu() -> NSMenu {
        let submenu = NSMenu()
        let apps = BlockableApps.listing(blocked: settings.blockedBundleIDs)

        let hint = NSMenuItem(title: "Typing in these apps shows as x", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        submenu.addItem(hint)
        submenu.addItem(.separator())

        for app in apps {
            let entry = item(app.name, #selector(toggleBlocked(_:)), checked: settings.blockedBundleIDs.contains(app.bundleID))
            entry.representedObject = app.bundleID
            entry.toolTip = app.bundleID
            submenu.addItem(entry)
        }
        return submenu
    }

    /// One checkable item per app. Ticking one means its keys are read as Vim
    /// commands - `ciw` as "change inner word" - instead of being looked up in
    /// that app's menus.
    private func vimMenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        let hint = NSMenuItem(title: "Read these apps' keys as Vim commands", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        submenu.addItem(hint)
        submenu.addItem(.separator())

        for app in BlockableApps.listing(blocked: settings.vimBundleIDs) {
            let entry = item(
                app.name,
                #selector(toggleVim(_:)),
                checked: settings.vimBundleIDs.contains(app.bundleID),
                enabled: settings.namesShortcuts
            )
            entry.representedObject = app.bundleID
            entry.toolTip = app.bundleID
            submenu.addItem(entry)
        }
        return submenu
    }

    private func item(
        _ title: String,
        _ action: Selector,
        key: String = "",
        checked: Bool = false,
        enabled: Bool = true
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = checked ? .on : .off
        item.isEnabled = enabled
        return item
    }

    // MARK: - Actions

    @objc private func showStatistics() { delegate?.menuBarDidRequestStatistics() }
    @objc private func showReplay() { delegate?.menuBarDidRequestReplay() }
    @objc private func toggleOverlay() { delegate?.menuBarDidToggleOverlayVisible() }
    @objc private func toggleClickThrough() { delegate?.menuBarDidToggleClickThrough() }
    @objc private func toggleHideWhenIdle() { delegate?.menuBarDidToggleHideWhenIdle() }
    @objc private func toggleClickRipples() { delegate?.menuBarDidToggleClickRipples() }
    @objc private func toggleNamesShortcuts() { delegate?.menuBarDidToggleNamesShortcuts() }
    @objc private func reset() { delegate?.menuBarDidRequestReset() }
    @objc private func openAccessibilitySettings() { delegate?.menuBarDidRequestAccessibilitySettings() }

    @objc private func selectEffectIntensity(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let intensity = EffectIntensity(rawValue: raw)
        else { return }
        delegate?.menuBarDidSelectEffectIntensity(intensity)
    }

    @objc private func toggleVim(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        delegate?.menuBarDidToggleVim(bundleID: bundleID)
    }

    @objc private func toggleBlocked(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        delegate?.menuBarDidToggleBlocked(bundleID: bundleID)
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.isEnabled.toggle()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

/// Thin wrapper over `SMAppService`, which only works for a real app bundle.
@MainActor
enum LaunchAtLogin {

    static var isSupported: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isEnabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
