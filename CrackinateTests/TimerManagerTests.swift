import XCTest
@testable import Crackinate

final class TimerManagerTests: XCTestCase {
    private var timers: TimerManager!

    override func setUp() {
        super.setUp()
        timers = TimerManager()
    }

    override func tearDown() {
        KeepAwakeMode.allCases.forEach(timers.stopTimer(for:))
        super.tearDown()
    }

    private func start(_ mode: KeepAwakeMode, in seconds: TimeInterval, _ onExpiry: @escaping () -> Void = {}) {
        timers.startTimer(for: mode, deadline: Date(timeIntervalSinceNow: seconds), onExpiry: onExpiry)
    }

    func testStartsInactive() {
        XCTAssertFalse(timers.isTimerActive)
        XCTAssertNil(timers.remainingTime)
    }

    func testExpiryClearsStateBeforeCallback() {
        let expired = expectation(description: "expired")
        start(.screen, in: 0.1) { [timers] in
            XCTAssertFalse(timers!.isTimerActive)
            expired.fulfill()
        }
        wait(for: [expired], timeout: 2)
    }

    func testModesExpireIndependently() {
        let screen = expectation(description: "screen"), lid = expectation(description: "lid")
        start(.screen, in: 0.1) { screen.fulfill() }
        start(.lid, in: 0.2) { lid.fulfill() }
        wait(for: [screen, lid], timeout: 2, enforceOrder: true)
    }

    func testStoppedTimerDoesNotFire() {
        start(.screen, in: 0.1) { XCTFail("fired after stop") }
        timers.stopTimer(for: .screen)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    }

    func testRestartReplacesTheSameModesTimer() {
        let second = expectation(description: "second")
        start(.screen, in: 0.1) { XCTFail("replaced timer fired") }
        start(.screen, in: 0.2) { second.fulfill() }
        wait(for: [second], timeout: 2)
    }

    func testRemainingTimeIsTheNextDeadline() throws {
        start(.screen, in: 100)
        start(.lid, in: 50)
        XCTAssertEqual(try XCTUnwrap(timers.remainingTime), 50, accuracy: 1)
    }

    func testPastDeadlineFiresImmediately() {
        let expired = expectation(description: "expired")
        start(.lid, in: -5) { expired.fulfill() }
        wait(for: [expired], timeout: 1)
    }

    func testExpireOverdueFiresOnlyWhatIsDue() {
        var fired: [KeepAwakeMode] = []
        start(.screen, in: 50) { fired.append(.screen) }
        start(.lid, in: 500) { fired.append(.lid) }
        timers.expireOverdue(now: Date(timeIntervalSinceNow: 100))
        XCTAssertEqual(fired, [.screen])
        XCTAssertNotNil(timers.deadline(for: .lid))
    }
}
