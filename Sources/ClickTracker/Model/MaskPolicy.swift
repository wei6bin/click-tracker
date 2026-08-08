import AppKit
import Carbon.HIToolbox
import Observation

/// Decides whether what is being typed right now should be withheld.
///
/// Two signals, either of which is enough:
///
/// - **Secure input.** Any process entering a password enables it system-wide -
///   `NSSecureTextField` does it for free, and so do the login window, Keychain
///   and password managers. It is a cheap local read, so it is asked fresh for
///   every key rather than cached.
/// - **The never-track list.** Apps the user has named, matched against
///   whichever one is frontmost.
///
/// The answer has to be right for the key being pressed *now*, so nothing here
/// is driven by a timer: it is recomputed at the moment of the press.
@MainActor
@Observable
final class MaskPolicy {

    enum Reason: Equatable {
        case secureInput
        case blockedApp(name: String)
    }

    /// Why input is currently being withheld, or `nil` when it is not.
    private(set) var reason: Reason?

    var isMasking: Bool { reason != nil }

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let secureInputIsOn: @MainActor () -> Bool
    @ObservationIgnored private let frontmostApp: @MainActor () -> AppIdentity?

    init(
        settings: AppSettings,
        secureInputIsOn: @escaping @MainActor () -> Bool = { IsSecureEventInputEnabled() },
        frontmostApp: @escaping @MainActor () -> AppIdentity? = { AppIdentity.frontmost }
    ) {
        self.settings = settings
        self.secureInputIsOn = secureInputIsOn
        self.frontmostApp = frontmostApp
    }

    /// Re-reads both signals and returns the verdict.
    @discardableResult
    func refresh() -> Reason? {
        let verdict = decide()
        if verdict != reason { reason = verdict }
        return verdict
    }

    private func decide() -> Reason? {
        // Secure input is checked first: it is the cheaper read, and it is the
        // one that means "a password is being typed" rather than "this app is
        // private", which is the better thing to report.
        if secureInputIsOn() { return .secureInput }

        guard let app = frontmostApp(), settings.blockedBundleIDs.contains(app.bundleID) else { return nil }
        return .blockedApp(name: app.name)
    }
}

/// An app as the never-track list refers to it: matched by bundle identifier,
/// shown by name.
struct AppIdentity: Equatable, Identifiable {
    let bundleID: String
    let name: String

    var id: String { bundleID }

    @MainActor
    static var frontmost: AppIdentity? {
        guard let app = NSWorkspace.shared.frontmostApplication, let bundleID = app.bundleIdentifier else { return nil }
        return AppIdentity(bundleID: bundleID, name: app.localizedName ?? bundleID)
    }
}
