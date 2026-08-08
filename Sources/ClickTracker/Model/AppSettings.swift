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
        defaults.register(defaults: [Key.overlayVisible: true])

        overlayVisible = defaults.bool(forKey: Key.overlayVisible)
        clickThrough = defaults.bool(forKey: Key.clickThrough)
        hideWhenIdle = defaults.bool(forKey: Key.hideWhenIdle)

        // An unrecognised value means a downgrade or a hand-edited plist, not
        // something worth failing over.
        keyboardTheme = defaults.string(forKey: Key.keyboardTheme)
            .flatMap(KeyboardTheme.init(rawValue:)) ?? .fallback
        effectIntensity = defaults.string(forKey: Key.effectIntensity)
            .flatMap(EffectIntensity.init(rawValue:)) ?? .fallback

        blockedBundleIDs = Set(defaults.stringArray(forKey: Key.blockedApps) ?? [])

        if let stored = defaults.string(forKey: Key.frame) {
            overlayFrame = NSRectFromString(stored)
        }
    }
}
