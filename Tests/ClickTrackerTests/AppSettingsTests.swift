import XCTest
@testable import ClickTracker

@MainActor
final class AppSettingsTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "ClickTrackerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testDefaultsOnAFreshInstall() {
        let settings = AppSettings(defaults: defaults)

        XCTAssertTrue(settings.overlayVisible)
        XCTAssertFalse(settings.clickThrough)
        XCTAssertFalse(settings.hideWhenIdle)
        XCTAssertNil(settings.overlayFrame)
        XCTAssertEqual(settings.keyboardTheme, .fallback)
        XCTAssertEqual(settings.effectIntensity, .fallback)
        XCTAssertTrue(settings.showsClickRipples)
        XCTAssertTrue(settings.namesShortcuts)
        XCTAssertEqual(settings.blockedBundleIDs, [])
    }

    /// A never-track list that forgot itself on quit would hand back the very
    /// thing it was asked to hide.
    func testTheNeverTrackListSurvivesARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.blockedBundleIDs = ["com.apple.Terminal", "com.1password.1password"]

        XCTAssertEqual(
            AppSettings(defaults: defaults).blockedBundleIDs,
            ["com.apple.Terminal", "com.1password.1password"]
        )
    }

    func testRemovingTheLastBlockedAppPersists() {
        let settings = AppSettings(defaults: defaults)
        settings.blockedBundleIDs = ["com.apple.Terminal"]
        settings.blockedBundleIDs = []

        XCTAssertEqual(AppSettings(defaults: defaults).blockedBundleIDs, [])
    }

    /// A colour that resets on relaunch is worse than not offering the choice.
    func testKeyboardThemeSurvivesARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.keyboardTheme = .magenta

        let reopened = AppSettings(defaults: defaults)
        XCTAssertEqual(reopened.keyboardTheme, .magenta)
    }

    func testEveryThemeRoundTrips() {
        for theme in KeyboardTheme.allCases {
            let settings = AppSettings(defaults: defaults)
            settings.keyboardTheme = theme

            XCTAssertEqual(AppSettings(defaults: defaults).keyboardTheme, theme, "\(theme.name) did not persist")
        }
    }

    /// A downgrade or a hand-edited plist should not leave the board colourless.
    func testUnknownStoredThemeFallsBack() {
        defaults.set("chartreuse", forKey: "keyboardTheme")

        XCTAssertEqual(AppSettings(defaults: defaults).keyboardTheme, .fallback)
    }

    /// Somebody who turned the effects off wants them off, and a panel that
    /// started throwing sparks again after a relaunch would be a bug with a
    /// long feedback loop.
    func testEveryEffectIntensityRoundTrips() {
        for intensity in EffectIntensity.allCases {
            let settings = AppSettings(defaults: defaults)
            settings.effectIntensity = intensity

            XCTAssertEqual(
                AppSettings(defaults: defaults).effectIntensity,
                intensity,
                "\(intensity.name) did not persist"
            )
        }
    }

    func testUnknownStoredEffectIntensityFallsBack() {
        defaults.set("pyrotechnic", forKey: "typingEffectIntensity")

        XCTAssertEqual(AppSettings(defaults: defaults).effectIntensity, .fallback)
    }

    func testOverlayFrameSurvivesARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.overlayFrame = CGRect(x: 12, y: 34, width: 150, height: 340)

        XCTAssertEqual(AppSettings(defaults: defaults).overlayFrame, CGRect(x: 12, y: 34, width: 150, height: 340))
    }

    func testOverlayTogglesSurviveARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.overlayVisible = false
        settings.clickThrough = true
        settings.hideWhenIdle = true

        let reopened = AppSettings(defaults: defaults)
        XCTAssertFalse(reopened.overlayVisible)
        XCTAssertTrue(reopened.clickThrough)
        XCTAssertTrue(reopened.hideWhenIdle)
    }

    /// Ships on: showing where a click landed is what the app is for, and a
    /// feature that starts switched off is one nobody finds.
    func testClickRipplesAreOnBeforeAnyoneChoosesAnything() {
        XCTAssertTrue(AppSettings(defaults: defaults).showsClickRipples)
    }

    func testTurningClickRipplesOffSurvivesARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.showsClickRipples = false

        XCTAssertFalse(AppSettings(defaults: defaults).showsClickRipples)
    }

    func testTurningShortcutNamingOffSurvivesARelaunch() {
        let settings = AppSettings(defaults: defaults)
        settings.namesShortcuts = false

        XCTAssertFalse(AppSettings(defaults: defaults).namesShortcuts)
    }
}
