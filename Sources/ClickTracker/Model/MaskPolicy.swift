import AppKit
import Carbon.HIToolbox
import Observation

/// Decides whether what is being typed right now should be withheld.
///
/// Three signals, any one of which is enough:
///
/// - **Secure input.** Any process entering a password enables it system-wide -
///   `NSSecureTextField` does it for free, and so do the login window, Keychain
///   and password managers. It is a cheap local read, so it is asked fresh for
///   every key rather than cached.
/// - **The never-track list.** Apps the user has named, matched against
///   whichever one is frontmost.
/// - **A terminal prompt.** A `sudo` password is typed into a plain window and
///   enables nothing, so the terminals themselves are asked whether one of them
///   is collecting a line it is not showing. See `PasswordPrompt`.
///
/// The answer has to be right for the key being pressed *now*, so nothing here
/// is driven by a timer: it is recomputed at the moment of the press.
@MainActor
@Observable
final class MaskPolicy {

    enum Reason: Equatable {
        case secureInput
        case passwordPrompt
        case blockedApp(name: String)
    }

    /// Why input is currently being withheld, or `nil` when it is not.
    private(set) var reason: Reason?

    var isMasking: Bool { reason != nil }

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let secureInputIsOn: @MainActor () -> Bool
    @ObservationIgnored private let frontmostApp: @MainActor () -> AppIdentity?
    @ObservationIgnored private let passwordPromptIsOpen: @MainActor () -> Bool

    init(
        settings: AppSettings,
        secureInputIsOn: @escaping @MainActor () -> Bool = { IsSecureEventInputEnabled() },
        frontmostApp: @escaping @MainActor () -> AppIdentity? = { AppIdentity.frontmost },
        passwordPromptIsOpen: @escaping @MainActor () -> Bool = { PasswordPrompt.isOpenInFrontmostApp() }
    ) {
        self.settings = settings
        self.secureInputIsOn = secureInputIsOn
        self.frontmostApp = frontmostApp
        self.passwordPromptIsOpen = passwordPromptIsOpen
    }

    /// Re-reads the signals and returns the verdict.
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

        // The list is a lookup against the app already in front, so it is asked
        // before the terminals are read. An app on it is withheld either way,
        // and this way the reading never happens.
        if let app = frontmostApp(), settings.blockedBundleIDs.contains(app.bundleID) {
            return .blockedApp(name: app.name)
        }

        // Last, because it is the one signal that costs anything: a pass over
        // the process table, and a read of each terminal a process is still
        // sitting in. Only apps with a shell running somewhere inside them get
        // that far.
        return passwordPromptIsOpen() ? .passwordPrompt : nil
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
