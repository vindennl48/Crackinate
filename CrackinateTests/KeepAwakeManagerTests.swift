import XCTest
@testable import Crackinate

final class KeepAwakeManagerTests: ManagerTestCase {

    // MARK: - Basics

    func testScreenOnAndOff() {
        manager.enableScreenAwake()
        XCTAssertTrue(manager.isScreenAwakeActive)
        XCTAssertTrue(persistence.screenAwakeEnabled)

        manager.disableScreenAwake()
        XCTAssertFalse(manager.isScreenAwakeActive)
        XCTAssertFalse(persistence.screenAwakeEnabled)
        XCTAssertEqual(sleep.calls, [], "screen mode must not touch pmset")
    }

    func testLidOnAndOff() {
        manager.enableLidClosePrevention()
        XCTAssertTrue(manager.isLidClosePreventionActive)
        XCTAssertTrue(persistence.lidSleepDisabled)

        manager.disableLidClosePrevention()
        XCTAssertFalse(manager.isLidClosePreventionActive)
        XCTAssertFalse(persistence.lidSleepDisabled)
        XCTAssertEqual(sleep.calls, [true, false])
    }

    func testDisablingWhenOffDoesNothing() {
        manager.disableAll()
        XCTAssertEqual(sleep.calls, [])
    }

    func testChangesPostNotifications() {
        let on = expectation(forNotification: .lidClosePreventionDidChange, object: nil) {
            ($0.object as? NSNumber)?.boolValue == true
        }
        manager.enableLidClosePrevention()
        wait(for: [on], timeout: 1)
    }

    // MARK: - Timers

    func testBothModesTurnOffWhenTheirTimersExpire() {
        var expired = 0
        manager.onSessionExpired = { expired += 1 }
        manager.enableScreenAwake(duration: 0.2)
        manager.enableLidClosePrevention(duration: 0.2)
        wait(seconds: 0.6)

        XCTAssertFalse(manager.isScreenAwakeActive)
        XCTAssertFalse(manager.isLidClosePreventionActive)
        XCTAssertEqual(sleep.disabled, false)
        XCTAssertEqual(expired, 1)
    }

    func testTurningOneModeOffKeepsTheOtherTimer() {
        manager.enableScreenAwake(duration: 60)
        manager.enableLidClosePrevention(duration: 60)
        manager.disableScreenAwake()
        XCTAssertNotNil(timers.deadline(for: .lid))
        XCTAssertNil(timers.deadline(for: .screen))
    }

    func testSwitchingToForeverCancelsTheTimers() {
        manager.enableScreenAwake(duration: 60)
        manager.enableLidClosePrevention(duration: 60)
        manager.enableScreenAwake()
        manager.enableLidClosePrevention()
        XCTAssertFalse(timers.isTimerActive)
        XCTAssertNil(persistence.lidDeadline)
        XCTAssertTrue(manager.isScreenAwakeActive && manager.isLidClosePreventionActive)
        XCTAssertEqual(sleep.calls, [true], "changing the timer must not run pmset again")
    }

    // MARK: - Failures

    func testFailedEnableReportsOff() {
        sleep.error = FakeError()
        var reported: Error?
        manager.enableLidClosePrevention(duration: 60) { reported = $0 }
        XCTAssertNotNil(reported)
        XCTAssertFalse(manager.isLidClosePreventionActive)
        XCTAssertFalse(persistence.lidSleepDisabled)
        XCTAssertFalse(timers.isTimerActive)
        XCTAssertEqual(manager.lastLidError, "pmset said no")
    }

    func testFailedDisableStillReportsOn() {
        manager.enableLidClosePrevention()
        sleep.error = FakeError()
        var failures = 0
        manager.onDisableFailed = { _ in failures += 1 }
        manager.disableLidClosePrevention()

        XCTAssertTrue(manager.isLidClosePreventionActive, "sleep is still disabled, so don't claim otherwise")
        XCTAssertTrue(persistence.lidSleepDisabled)
        XCTAssertTrue(persistence.lidCleanupPending)
        XCTAssertEqual(failures, 1)

        sleep.error = nil
        manager.disableLidClosePrevention()
        XCTAssertFalse(manager.isLidClosePreventionActive)
        XCTAssertFalse(persistence.lidCleanupPending)
    }

    // MARK: - Overlapping requests

    func testTurningOffWhileTurningOnEndsOff() {
        worker.isHeld = true
        manager.enableLidClosePrevention()
        manager.disableLidClosePrevention()
        worker.flush()
        XCTAssertFalse(manager.isLidClosePreventionActive)
        XCTAssertEqual(sleep.disabled, false)
    }

    func testTurningOnWhileTurningOffEndsOn() {
        manager.enableLidClosePrevention()
        worker.isHeld = true
        manager.disableLidClosePrevention()
        manager.enableLidClosePrevention()
        worker.flush()
        XCTAssertTrue(manager.isLidClosePreventionActive)
        XCTAssertEqual(sleep.disabled, true)
        XCTAssertFalse(persistence.lidCleanupPending)
    }

    // MARK: - Quitting

    func testShutDownRestoresSleep() {
        manager.enableScreenAwake()
        manager.enableLidClosePrevention()
        manager.shutDown()
        XCTAssertEqual(sleep.disabled, false)
        XCTAssertFalse(manager.isAnyActive)
    }

    func testShutDownWhileStillTurningOnRestoresSleep() {
        worker.isHeld = true
        manager.enableLidClosePrevention()
        manager.shutDown()
        XCTAssertEqual(sleep.disabled, false)
    }

    func testFailedShutDownIsFinishedAtNextLaunch() {
        manager.enableLidClosePrevention()
        sleep.error = FakeError()
        manager.shutDown()
        XCTAssertEqual(sleep.disabled, true)

        sleep.error = nil
        relaunch()
        XCTAssertEqual(manager.performStateRestoration(), .turningOff)
        XCTAssertEqual(sleep.disabled, false)
    }

    // MARK: - After a crash

    func testCrashDuringTimedSessionKeepsTheDeadline() throws {
        manager.enableLidClosePrevention(duration: 60)
        let deadline = try XCTUnwrap(timers.deadline(for: .lid))
        relaunch()
        XCTAssertEqual(manager.performStateRestoration(), .resumed)
        XCTAssertTrue(manager.isLidClosePreventionActive)
        let restored = try XCTUnwrap(timers.deadline(for: .lid))
        XCTAssertEqual(restored.timeIntervalSince(deadline), 0, accuracy: 0.01)
    }

    func testSessionThatEndedWhileNotRunningIsTurnedOff() {
        manager.enableLidClosePrevention(duration: 60)
        relaunch()
        XCTAssertEqual(manager.performStateRestoration(now: Date(timeIntervalSinceNow: 120)), .turningOff)
        XCTAssertEqual(sleep.disabled, false)
        XCTAssertFalse(manager.isLidClosePreventionActive)
    }

    func testUnlimitedSessionIsResumed() {
        manager.enableLidClosePrevention()
        relaunch()
        XCTAssertEqual(manager.performStateRestoration(), .resumed)
        XCTAssertFalse(timers.isTimerActive)
    }

    func testStaleSettingsAreCleared() {
        persistence.lidSleepDisabled = true
        persistence.screenAwakeEnabled = true
        XCTAssertEqual(manager.performStateRestoration(), .clean)
        XCTAssertFalse(persistence.lidSleepDisabled)
        XCTAssertFalse(persistence.screenAwakeEnabled)
    }

    func testSleepDisabledBySomethingElseIsReportedNotChanged() {
        sleep.disabled = true
        XCTAssertEqual(manager.performStateRestoration(), .disabledElsewhere)
        XCTAssertEqual(sleep.calls, [])

        manager.restoreNormalSleep()
        XCTAssertEqual(sleep.disabled, false)
    }

    func testUnreadablePmsetKeepsTheRecord() {
        persistence.lidSleepDisabled = true
        sleep.disabled = nil
        XCTAssertEqual(manager.performStateRestoration(), .unknown)
        XCTAssertTrue(persistence.lidSleepDisabled)
    }
}
