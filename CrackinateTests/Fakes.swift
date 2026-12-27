import XCTest
@testable import Crackinate

/// Stands in for pmset, so tests never change this Mac's sleep settings.
final class FakeSleep: SleepControlling {
    var disabled: Bool? = false
    var error: Error?
    private(set) var calls: [Bool] = []

    func isSleepDisabled() -> Bool? { disabled }

    func setDisableSleep(_ disable: Bool) throws {
        calls.append(disable)
        if let error { throw error }
        disabled = disable
    }
}

/// Runs work immediately, or holds it until `flush()` to test overlapping requests.
final class FakeWorker: LidWorker {
    var isHeld = false
    private var held: [() -> Void] = []

    override func run(_ work: @escaping () -> Error?, then done: @escaping (Error?) -> Void) {
        if isHeld { held.append { done(work()) } } else { done(work()) }
    }

    override func runSync(_ work: () -> Error?) -> Error? {
        flush()
        return work()
    }

    func flush() {
        let jobs = held
        held = []
        jobs.forEach { $0() }
    }
}

struct FakeError: LocalizedError {
    var errorDescription: String? { "pmset said no" }
}

/// Gives each test its own settings store, timers and fake pmset.
class ManagerTestCase: XCTestCase {
    var sleep: FakeSleep!
    var worker: FakeWorker!
    var timers: TimerManager!
    var persistence: PersistenceManager!
    var manager: KeepAwakeManager!
    var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "CrackinateTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        persistence = PersistenceManager(defaults: defaults)
        persistence.registerDefaults()
        sleep = FakeSleep()
        worker = FakeWorker()
        relaunch()
    }

    override func tearDown() {
        manager.disableScreenAwake()
        KeepAwakeMode.allCases.forEach(timers.stopTimer(for:))
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    /// A new process: memory is gone, saved settings and pmset state remain.
    func relaunch() {
        timers = TimerManager()
        manager = KeepAwakeManager(sleep: sleep, persistence: persistence, timers: timers, worker: worker)
    }

    func wait(seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }
}
