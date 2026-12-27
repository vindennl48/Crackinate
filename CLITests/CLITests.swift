import XCTest
@testable import CrackinateCLI

final class CLIParseDurationTests: XCTestCase {

    func test5Minutes() {
        XCTAssertEqual(parseDuration("5m"), 300)
        XCTAssertEqual(parseDuration("5min"), 300)
    }

    func test15Minutes() {
        XCTAssertEqual(parseDuration("15m"), 900)
        XCTAssertEqual(parseDuration("15min"), 900)
    }

    func test30Minutes() {
        XCTAssertEqual(parseDuration("30m"), 1800)
        XCTAssertEqual(parseDuration("30min"), 1800)
    }

    func test1Hour() {
        XCTAssertEqual(parseDuration("1h"), 3600)
        XCTAssertEqual(parseDuration("1hr"), 3600)
    }

    func test2Hours() {
        XCTAssertEqual(parseDuration("2h"), 7200)
        XCTAssertEqual(parseDuration("2hr"), 7200)
    }

    func testForever() {
        XCTAssertEqual(parseDuration("forever"), 0)
    }

    func testInvalidDuration() {
        XCTAssertNil(parseDuration("10m"))
        XCTAssertNil(parseDuration("abc"))
        XCTAssertNil(parseDuration(""))
        XCTAssertNil(parseDuration("5mins"))
        XCTAssertNil(parseDuration("1hour"))
    }

    func testCaseInsensitive() {
        XCTAssertEqual(parseDuration("5M"), 300)
        XCTAssertEqual(parseDuration("30Min"), 1800)
        XCTAssertEqual(parseDuration("1H"), 3600)
        XCTAssertEqual(parseDuration("Forever"), 0)
    }

    func testWhitespace() {
        XCTAssertNil(parseDuration(" 5m"))
        XCTAssertNil(parseDuration("5m "))
        XCTAssertNil(parseDuration(" 5m "))
    }
}

final class CLIStatusTests: XCTestCase {

    func testReplyParsing() {
        let status = AppStatus(userInfo: ["status": "Screen awake", "screen": true, "lid": false, "timer": true])
        XCTAssertEqual(status, AppStatus(text: "Screen awake", screen: true, timer: true))
        XCTAssertNil(AppStatus(userInfo: nil))
        XCTAssertNil(AppStatus(userInfo: ["screen": true]))
    }

    func testExpectationChecksOnlyWhatIsSet() {
        let screenOnly = AppStatus(text: "", screen: true)
        XCTAssertTrue(Expectation(screen: true).isMet(by: screenOnly))
        XCTAssertFalse(Expectation(screen: true, lid: true).isMet(by: screenOnly))
        XCTAssertFalse(Expectation(timer: true).isMet(by: screenOnly))
    }

    func testFailureMessageExplainsLidErrors() {
        let status = AppStatus(text: "Screen awake", screen: true, lidError: "no root")
        let message = failureMessage(expected: Expectation(screen: true, lid: true), actual: status)
        XCTAssertTrue(message.contains("no root"))
        XCTAssertTrue(message.contains("one-time setup"))
    }

    func testFailureMessageIgnoresUnrelatedLidErrors() {
        let status = AppStatus(text: "Inactive", lidError: "no root")
        let message = failureMessage(expected: Expectation(screen: true), actual: status)
        XCTAssertFalse(message.contains("no root"))
    }
}

final class CLINotificationNamesTests: XCTestCase {

    func testNotificationNamesAreUnique() {
        let names: Set<String> = [
            notificationActivate,
            notificationDeactivate,
            notificationScreenOn,
            notificationScreenOff,
            notificationLidOn,
            notificationLidOff,
            notificationStatus,
            notificationTimer,
            notificationStatusReply,
        ]
        // All 9 notifications should be unique
        XCTAssertEqual(names.count, 9)
    }

    func testNotificationNamesHaveCorrectPrefix() {
        XCTAssertTrue(notificationActivate.hasPrefix("com.crackinate."))
        XCTAssertTrue(notificationDeactivate.hasPrefix("com.crackinate."))
        XCTAssertTrue(notificationStatus.hasPrefix("com.crackinate."))
    }

    func testStatusReplyHasCorrectName() {
        XCTAssertEqual(notificationStatusReply, "com.crackinate.statusReply")
    }
}
