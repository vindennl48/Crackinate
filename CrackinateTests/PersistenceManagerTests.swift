import XCTest
@testable import Crackinate

final class PersistenceManagerTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settings: PersistenceManager!

    override func setUp() {
        super.setUp()
        suiteName = "CrackinateTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        settings = PersistenceManager(defaults: defaults)
        settings.registerDefaults()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testDefaults() {
        XCTAssertFalse(settings.screenAwakeEnabled)
        XCTAssertFalse(settings.lidSleepDisabled)
        XCTAssertFalse(settings.lidCleanupPending)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertFalse(settings.dimDisplayWhenLidClosed)
        XCTAssertEqual(settings.timerDuration, 0)
        XCTAssertNil(settings.lidDeadline)
        XCTAssertNil(settings.firstLaunchDate)
        XCTAssertTrue(settings.autoDisableOnThermal, "safety settings start on")
        XCTAssertTrue(settings.warnOnBatteryLidClosed, "safety settings start on")
    }

    func testValuesAreSaved() {
        let deadline = Date(timeIntervalSince1970: 1_800_000_000)
        settings.lidSleepDisabled = true
        settings.lidDeadline = deadline
        settings.lidCleanupPending = true
        settings.timerDuration = 900
        settings.warnOnBatteryLidClosed = false

        let reread = PersistenceManager(defaults: UserDefaults(suiteName: suiteName)!)
        XCTAssertTrue(reread.lidSleepDisabled)
        XCTAssertEqual(reread.lidDeadline, deadline)
        XCTAssertTrue(reread.lidCleanupPending)
        XCTAssertEqual(reread.timerDuration, 900)
        XCTAssertFalse(reread.warnOnBatteryLidClosed)
    }

    func testDeadlineCanBeCleared() {
        settings.lidDeadline = Date()
        settings.lidDeadline = nil
        XCTAssertNil(settings.lidDeadline)
    }
}
