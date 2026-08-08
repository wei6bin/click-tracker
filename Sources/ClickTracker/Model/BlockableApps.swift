import AppKit

/// Builds the choices offered in the never-track menu.
@MainActor
enum BlockableApps {

    /// Apps with a user interface that are running now, plus anything already
    /// on the list. Blocked apps stay listed after they quit, otherwise the
    /// only way to take one off the list would be to launch it again.
    static func listing(blocked: Set<String>, running: [AppIdentity]? = nil) -> [AppIdentity] {
        var byBundleID: [String: AppIdentity] = [:]
        for app in running ?? runningApps() where app.bundleID != ownBundleID {
            byBundleID[app.bundleID] = app
        }
        for bundleID in blocked where byBundleID[bundleID] == nil {
            byBundleID[bundleID] = AppIdentity(bundleID: bundleID, name: name(of: bundleID))
        }
        return byBundleID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Only `.regular` apps: agents and daemons have nothing to type into.
    static func runningApps() -> [AppIdentity] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, let bundleID = app.bundleIdentifier else { return nil }
            return AppIdentity(bundleID: bundleID, name: app.localizedName ?? bundleID)
        }
    }

    private static var ownBundleID: String? { Bundle.main.bundleIdentifier }

    /// The display name of an app that is not running. Falls back to the bundle
    /// identifier, which is ugly but still recognisable and still unblockable.
    private static func name(of bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
    }
}
