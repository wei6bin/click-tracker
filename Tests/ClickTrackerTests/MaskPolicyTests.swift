import XCTest
@testable import ClickTracker

@MainActor
final class MaskPolicyTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settings: AppSettings!

    private let terminal = AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")
    private let notes = AppIdentity(bundleID: "com.apple.Notes", name: "Notes")

    override func setUp() {
        super.setUp()
        suiteName = "ClickTrackerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        settings = AppSettings(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        settings = nil
        defaults = nil
        super.tearDown()
    }

    private func policy(secure: @escaping () -> Bool = { false }, front: AppIdentity? = nil) -> MaskPolicy {
        MaskPolicy(settings: settings, secureInputIsOn: secure, frontmostApp: { front })
    }

    // MARK: - Nothing to hide

    func testOrdinaryTypingIsNotMasked() {
        XCTAssertNil(policy(front: notes).refresh())
    }

    func testAnUnknownFrontmostAppIsNotMasked() {
        settings.blockedBundleIDs = ["com.apple.Terminal"]

        XCTAssertNil(policy(front: nil).refresh())
    }

    // MARK: - Secure input

    func testSecureInputMasks() {
        XCTAssertEqual(policy(secure: { true }, front: notes).refresh(), .secureInput)
    }

    /// Reads the flag again for every press rather than trusting a cached
    /// answer: a password field can take focus between two keys.
    func testSecureInputIsRereadEveryTime() {
        var secure = false
        let policy = policy(secure: { secure }, front: notes)

        XCTAssertNil(policy.refresh())
        secure = true
        XCTAssertEqual(policy.refresh(), .secureInput)
        secure = false
        XCTAssertNil(policy.refresh())
    }

    // MARK: - Never-track list

    func testBlockedAppMasksAndIsNamed() {
        settings.blockedBundleIDs = ["com.apple.Terminal"]

        XCTAssertEqual(policy(front: terminal).refresh(), .blockedApp(name: "Terminal"))
    }

    func testBlockingTakesEffectWithoutARelaunch() {
        let policy = policy(front: terminal)
        XCTAssertNil(policy.refresh())

        settings.blockedBundleIDs.insert("com.apple.Terminal")

        XCTAssertEqual(policy.refresh(), .blockedApp(name: "Terminal"))
    }

    func testUnblockingRestoresTracking() {
        settings.blockedBundleIDs = ["com.apple.Terminal"]
        let policy = policy(front: terminal)
        XCTAssertNotNil(policy.refresh())

        settings.blockedBundleIDs.remove("com.apple.Terminal")

        XCTAssertNil(policy.refresh())
    }

    /// A password field wins over the app list, because "password field" is the
    /// more useful thing to report when both are true.
    func testSecureInputOutranksTheAppList() {
        settings.blockedBundleIDs = ["com.apple.Terminal"]

        XCTAssertEqual(policy(secure: { true }, front: terminal).refresh(), .secureInput)
    }

    func testIsMaskingTracksTheReason() {
        var secure = false
        let policy = policy(secure: { secure }, front: notes)

        policy.refresh()
        XCTAssertFalse(policy.isMasking)

        secure = true
        policy.refresh()
        XCTAssertTrue(policy.isMasking)
    }

    // MARK: - The stand-in key

    /// The masked sentinel has to miss every real key code, or a password would
    /// light up a key on the replay board.
    func testMaskedSentinelCollidesWithNothing() {
        XCTAssertGreaterThan(KeyNamer.Masked.keyCode, 0x7F)
        XCTAssertNotEqual(KeyNamer.Masked.keyCode, KeyNamer.Mouse.leftKeyCode)
        XCTAssertNotEqual(KeyNamer.Masked.keyCode, KeyNamer.Mouse.rightKeyCode)
        XCTAssertFalse(KeyboardLayout.rows.flatMap(\.slots).contains { slot in
            switch slot {
            case .key(let cap): cap.keyCode == KeyNamer.Masked.keyCode
            case .stacked(let top, let bottom):
                top.keyCode == KeyNamer.Masked.keyCode || bottom.keyCode == KeyNamer.Masked.keyCode
            case .gap: false
            }
        })
    }

    func testMaskedKeyShowsAsX() {
        XCTAssertEqual(KeyNamer.Masked.identity.symbol, "x")
        XCTAssertEqual(KeyNamer.Masked.identity.name, "Masked")
    }
}
