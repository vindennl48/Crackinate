import Foundation

// MARK: - Notification Names

let notificationActivate   = "com.crackinate.activate"
let notificationDeactivate = "com.crackinate.deactivate"
let notificationScreenOn   = "com.crackinate.screenOn"
let notificationScreenOff  = "com.crackinate.screenOff"
let notificationLidOn      = "com.crackinate.lidOn"
let notificationLidOff     = "com.crackinate.lidOff"
let notificationStatus     = "com.crackinate.status"
let notificationTimer      = "com.crackinate.timer"
let notificationStatusReply = "com.crackinate.statusReply"

// MARK: - Helpers

/// Post a distributed notification to the running Crackinate app.
func postNotification(_ name: String, userInfo: [String: Any]? = nil) {
    DistributedNotificationCenter.default().postNotificationName(
        NSNotification.Name(name),
        object: nil,
        userInfo: userInfo,
        deliverImmediately: true
    )
}

/// Parse a human-readable duration string into seconds.
func parseDuration(_ s: String) -> Int? {
    let lower = s.lowercased()
    if lower == "5m"  || lower == "5min"  { return 300 }
    if lower == "15m" || lower == "15min" { return 900 }
    if lower == "30m" || lower == "30min" { return 1800 }
    if lower == "1h"  || lower == "1hr"   { return 3600 }
    if lower == "2h"  || lower == "2hr"   { return 7200 }
    if lower == "forever" { return 0 }
    return nil
}

/// What the app reports about itself.
struct AppStatus: Equatable {
    var text: String
    var screen = false
    var lid = false
    var timer = false
    var lidError: String?

    init(text: String, screen: Bool = false, lid: Bool = false, timer: Bool = false, lidError: String? = nil) {
        self.text = text
        self.screen = screen
        self.lid = lid
        self.timer = timer
        self.lidError = lidError
    }

    init?(userInfo: [AnyHashable: Any]?) {
        guard let userInfo, let text = userInfo["status"] as? String else { return nil }
        self.init(
            text: text,
            screen: userInfo["screen"] as? Bool ?? false,
            lid: userInfo["lid"] as? Bool ?? false,
            timer: userInfo["timer"] as? Bool ?? false,
            lidError: userInfo["lidError"] as? String
        )
    }
}

/// Ask the running app for its status. Returns nil if it doesn't answer in time.
func getStatus(timeout: TimeInterval = 2) -> AppStatus? {
    var reply: AppStatus?
    let center = DistributedNotificationCenter.default()
    let observer = center.addObserver(
        forName: NSNotification.Name(notificationStatusReply), object: nil, queue: nil
    ) { reply = AppStatus(userInfo: $0.userInfo) }
    defer { center.removeObserver(observer) }

    postNotification(notificationStatus)
    let deadline = Date(timeIntervalSinceNow: timeout)
    while reply == nil, Date() < deadline {
        RunLoop.current.run(mode: .default, before: min(deadline, Date(timeIntervalSinceNow: 0.05)))
    }
    return reply
}

/// The state a command should produce. nil fields don't matter.
struct Expectation: Equatable {
    var screen: Bool?
    var lid: Bool?
    var timer: Bool?

    func isMet(by status: AppStatus) -> Bool {
        (screen == nil || screen == status.screen)
            && (lid == nil || lid == status.lid)
            && (timer == nil || timer == status.timer)
    }
}

/// Explain why the app didn't reach the expected state.
func failureMessage(expected: Expectation, actual: AppStatus?) -> String {
    guard let actual else { return "Crackinate stopped responding." }
    var message = "Crackinate didn't do that. Current state: \(actual.text)"
    if let error = actual.lidError, expected.lid != nil, expected.lid != actual.lid {
        message += "\n  \(error)"
        if expected.lid == true {
            message += "\n  If you haven't done the one-time setup, turn on \"Prevent Lid Sleep\" in the Crackinate menu."
        }
    }
    return message
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// Send a command, then wait until the app confirms it. Exits non-zero if it doesn't.
func perform(_ name: String, userInfo: [String: Any]? = nil, expecting expected: Expectation) {
    guard getStatus() != nil else { fail("Could not reach Crackinate. Is it running?") }
    postNotification(name, userInfo: userInfo)

    let deadline = Date(timeIntervalSinceNow: 5)
    var latest: AppStatus?
    repeat {
        latest = getStatus()
        if let latest, expected.isMet(by: latest) {
            print(latest.text)
            return
        }
        Thread.sleep(forTimeInterval: 0.2)
    } while Date() < deadline
    fail(failureMessage(expected: expected, actual: latest))
}

/// Print usage information.
func printUsage() {
    print("""
    Crackinate CLI — control keep-awake from the terminal.

    Commands:
      activate              Turn ON screen awake + lid-close prevention
      deactivate            Turn OFF all keep-awake modes
      screen on|off         Toggle screen awake
      lid on|off            Toggle lid-close prevention
      status                Show current keep-awake state
      timer 5m|15m|30m|1h|2h|forever
                            Activate, then turn off after that long

    Examples:
      crackinate activate
      crackinate screen on
      crackinate timer 30m
      crackinate status
    """)
}
