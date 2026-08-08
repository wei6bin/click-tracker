import Foundation
import Observation

/// User preferences, mirrored into `UserDefaults` so they survive a relaunch.
@MainActor
@Observable
final class AppSettings {

    private enum Key {
        static let overlayVisible = "overlayVisible"
        static let clickThrough = "overlayClickThrough"
        static let hideWhenIdle = "overlayHideWhenIdle"
        static let frame = "overlayFrame"
        static let keyboardTheme = "keyboardTheme"
        static let effectIntensity = "typingEffectIntensity"
        static let clickRipples = "showsClickRipples"
        static let namesShortcuts = "namesShortcuts"
        static let vimApps = "vimApps"
        static let blockedApps = "blockedApps"
    }

    private let defaults: UserDefaults

    var overlayVisible: Bool { didSet { defaults.set(overlayVisible, forKey: Key.overlayVisible) } }
    var clickThrough: Bool { didSet { defaults.set(clickThrough, forKey: Key.clickThrough) } }
    var hideWhenIdle: Bool { didSet { defaults.set(hideWhenIdle, forKey: Key.hideWhenIdle) } }

    /// Colour of the replay keyboard's heat and press flashes, and of the
    /// overlay's glow and specks.
    var keyboardTheme: KeyboardTheme { didSet { defaults.set(keyboardTheme.rawValue, forKey: Key.keyboardTheme) } }

    /// How much the overlay reacts to being typed at.
    var effectIntensity: EffectIntensity { didSet { defaults.set(effectIntensity.rawValue, forKey: Key.effectIntensity) } }

    /// Whether a ring is opened on the desktop where each click lands.
    ///
    /// Its own switch rather than a step on `effectIntensity`, because it is not
    /// the same kind of thing. The panel's effects are decoration on information
    /// already shown; this is the only place the app says *where* you clicked,
    /// so someone running the panel with no effects at all may still want it.
    var showsClickRipples: Bool { didSet { defaults.set(showsClickRipples, forKey: Key.clickRipples) } }

    /// Whether a shortcut chip is labelled with what it does in the app it was
    /// pressed in - `⇧⌘S` shown as `Save As…`.
    ///
    /// Worth its own switch because it is the one feature that reads something
    /// out of another app rather than off the keyboard, and because it is the
    /// one that can be wrong: a menu title is only as current as the last time
    /// the menus were read.
    var namesShortcuts: Bool { didSet { defaults.set(namesShortcuts, forKey: Key.namesShortcuts) } }

    /// Bundle identifiers of apps whose keys are read as Vim commands rather
    /// than looked up in a menu. A list of apps rather than a detector: Neovim
    /// under tmux or over ssh cannot be found from outside, and the same
    /// bindings turn up in editors that are not Vim at all.
    var vimBundleIDs: Set<String> {
        didSet { defaults.set(vimBundleIDs.sorted(), forKey: Key.vimApps) }
    }

    /// Bundle identifiers of apps whose typing is never recorded. Stored sorted
    /// so the plist stays readable and diffable by hand.
    var blockedBundleIDs: Set<String> {
        didSet { defaults.set(blockedBundleIDs.sorted(), forKey: Key.blockedApps) }
    }

    /// Where the user last dragged and sized the overlay, in screen
    /// coordinates. `nil` until it has been placed for the first time.
    var overlayFrame: CGRect? {
        didSet {
            guard let overlayFrame else { return }
            defaults.set(NSStringFromRect(overlayFrame), forKey: Key.frame)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.overlayVisible: true, Key.clickRipples: true, Key.namesShortcuts: true])

        overlayVisible = defaults.bool(forKey: Key.overlayVisible)
        clickThrough = defaults.bool(forKey: Key.clickThrough)
        hideWhenIdle = defaults.bool(forKey: Key.hideWhenIdle)
        showsClickRipples = defaults.bool(forKey: Key.clickRipples)
        namesShortcuts = defaults.bool(forKey: Key.namesShortcuts)

        // An unrecognised value means a downgrade or a hand-edited plist, not
        // something worth failing over.
        keyboardTheme = defaults.string(forKey: Key.keyboardTheme)
            .flatMap(KeyboardTheme.init(rawValue:)) ?? .fallback
        effectIntensity = defaults.string(forKey: Key.effectIntensity)
            .flatMap(EffectIntensity.init(rawValue:)) ?? .fallback

        blockedBundleIDs = Set(defaults.stringArray(forKey: Key.blockedApps) ?? [])
        vimBundleIDs = Set(defaults.stringArray(forKey: Key.vimApps) ?? [])

        if let stored = defaults.string(forKey: Key.frame) {
            overlayFrame = NSRectFromString(stored)
        }
    }
}
