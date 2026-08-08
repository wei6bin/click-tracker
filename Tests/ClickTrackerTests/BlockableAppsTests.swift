import XCTest
@testable import ClickTracker

@MainActor
final class BlockableAppsTests: XCTestCase {

    private let notes = AppIdentity(bundleID: "com.apple.Notes", name: "Notes")
    private let terminal = AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")

    func testRunningAppsAreListedByName() {
        let listing = BlockableApps.listing(blocked: [], running: [terminal, notes])

        XCTAssertEqual(listing.map(\.name), ["Notes", "Terminal"])
    }

    /// Otherwise the only way to take an app off the list would be to launch it
    /// again just to untick it.
    func testABlockedAppStaysListedAfterItQuits() {
        let listing = BlockableApps.listing(blocked: ["com.apple.Terminal"], running: [notes])

        XCTAssertEqual(listing.map(\.bundleID), ["com.apple.Notes", "com.apple.Terminal"])
    }

    func testARunningBlockedAppIsListedOnce() {
        let listing = BlockableApps.listing(blocked: ["com.apple.Notes"], running: [notes])

        XCTAssertEqual(listing.map(\.bundleID), ["com.apple.Notes"])
    }

    func testDuplicateRunningEntriesCollapse() {
        let listing = BlockableApps.listing(blocked: [], running: [notes, notes])

        XCTAssertEqual(listing.count, 1)
    }
}
