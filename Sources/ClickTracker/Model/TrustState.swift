import Foundation
import Observation
import os

/// Whether the process is currently allowed to observe key presses.
///
/// Polled rather than observed: TCC sends no notification when a grant changes,
/// and the answer can flip at any moment - a rebuild invalidates the grant, and
/// the permission can be revoked from System Settings while the app runs.
///
/// This matters more than it looks. An untrusted process still receives mouse
/// clicks and modifier keys from a global monitor; only `keyDown` is withheld.
/// So without this the app goes half deaf while looking alive: the overlay keeps
/// flashing `⇧` and `Click` chips, and the missing letters read as a bug in the
/// app rather than a permission that needs granting.
@MainActor
@Observable
final class TrustState {

    private static let log = Logger(subsystem: "com.weibin.ClickTracker", category: "trust")

    private(set) var isTrusted: Bool

    /// Called on every genuine change, with the new value.
    @ObservationIgnored var onChange: ((Bool) -> Void)?

    @ObservationIgnored private let probe: () -> Bool
    @ObservationIgnored private let pollInterval: TimeInterval
    @ObservationIgnored private var timer: Timer?

    init(pollInterval: TimeInterval = 2, probe: @escaping () -> Bool = { KeyMonitor.isTrusted }) {
        self.probe = probe
        self.pollInterval = pollInterval
        isTrusted = probe()
        Self.log.notice("accessibility trust at launch: \(self.isTrusted, privacy: .public)")
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Re-reads the answer, reporting only when it actually changed.
    func refresh() {
        let trusted = probe()
        guard trusted != isTrusted else { return }
        isTrusted = trusted
        Self.log.notice("accessibility trust changed: \(trusted, privacy: .public)")
        onChange?(trusted)
    }
}
