import Foundation

extension Notification.Name {
    /// Posted when screen-awake state changes. Object is `true`/`false` as NSNumber.
    static let screenAwakeDidChange = Notification.Name("CrackinateScreenAwakeDidChange")
    /// Posted when lid-close prevention state changes. Object is `true`/`false` as NSNumber.
    static let lidClosePreventionDidChange = Notification.Name("CrackinateLidClosePreventionDidChange")
}

/// Owns the screen-sleep assertion and lid-close sleep prevention. Main thread only.
///
/// `disablesleep` is system-wide and outlives this process, so lid state always reflects
/// what pmset confirmed: if turning it off fails, the mode stays "active" and is retried.
final class KeepAwakeManager {
    static let shared = KeepAwakeManager()

    enum Restoration: Equatable {
        /// Sleep is allowed; nothing to do.
        case clean
        /// A previous session was still valid and has been resumed.
        case resumed
        /// A previous session had ended, so it is being turned off.
        case turningOff
        /// Sleep is disabled, but not by us.
        case disabledElsewhere
        /// pmset could not be read.
        case unknown
    }

    private let sleep: SleepControlling
    private let persistence: PersistenceManager
    private let timers: TimerManager
    private let worker: LidWorker
    private static let cleanupRetryDelay: TimeInterval = 30

    init(
        sleep: SleepControlling = PmsetController(),
        persistence: PersistenceManager = .shared,
        timers: TimerManager = .shared,
        worker: LidWorker = LidWorker()
    ) {
        self.sleep = sleep
        self.persistence = persistence
        self.timers = timers
        self.worker = worker
    }

    /// Called when a timed session ends and nothing is keeping the Mac awake any more.
    var onSessionExpired: (() -> Void)?
    /// Called when normal sleep could not be restored.
    var onDisableFailed: ((Error) -> Void)?

    // MARK: - Screen Sleep

    private var screenActivity: NSObjectProtocol?
    var isScreenAwakeActive: Bool { screenActivity != nil }

    /// Prevent idle sleep. If already active, only the timer changes; `nil` means no time limit.
    func enableScreenAwake(duration: TimeInterval? = nil) {
        if screenActivity == nil {
            screenActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled],
                reason: "Crackinate: User requested keep-awake mode"
            )
        }
        persistence.screenAwakeEnabled = true

        if let duration {
            timers.startTimer(for: .screen, deadline: Date(timeIntervalSinceNow: duration)) { [weak self] in
                guard let self else { return }
                self.disableScreenAwake()
                if !self.isAnyActive { self.onSessionExpired?() }
            }
        } else {
            timers.stopTimer(for: .screen)
        }
        postScreenChange()
    }

    func disableScreenAwake() {
        guard let activity = screenActivity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        screenActivity = nil
        persistence.screenAwakeEnabled = false
        timers.stopTimer(for: .screen)
        postScreenChange()
    }

    // MARK: - Lid-Close Prevention

    /// Whether lid-close sleep is prevented, as last confirmed by pmset.
    private(set) var isLidClosePreventionActive = false
    /// Why the last enable or disable failed; nil after a success.
    private(set) var lastLidError: String?

    /// What was last asked for. Differs from the confirmed state while pmset runs or after a failure.
    private var lidWanted = false
    /// Identifies the newest request, so results of superseded ones are ignored.
    private var lidRequest = 0

    /// Prevent lid-close sleep. If already active, only the timer changes; `nil` means no time limit.
    func enableLidClosePrevention(duration: TimeInterval? = nil, completion: ((Error?) -> Void)? = nil) {
        let deadline = duration.map { Date(timeIntervalSinceNow: $0) }
        persistence.lidCleanupPending = false

        if isLidClosePreventionActive && lidWanted {
            setLidDeadline(deadline)
            postLidChange()
            completion?(nil)
            return
        }

        lidWanted = true
        lidRequest += 1
        let request = lidRequest
        // Recorded before pmset runs, so a crash in between is still cleaned up at next launch.
        persistence.lidSleepDisabled = true
        persistence.lidDeadline = deadline

        let sleep = self.sleep
        worker.run({ Self.error { try sleep.setDisableSleep(true) } }) { [weak self] error in
            guard let self, request == self.lidRequest else { return }
            self.lastLidError = error?.localizedDescription
            if error != nil {
                if self.sleep.isSleepDisabled() == false {
                    self.markLidOff()
                } else {
                    // pmset may have applied the change without confirming it: undo it.
                    self.turnLidOff()
                }
            } else {
                self.isLidClosePreventionActive = true
                self.persistence.lidSleepDisabled = true
                self.setLidDeadline(deadline)
                self.postLidChange()
            }
            completion?(error)
        }
    }

    /// Allow lid-close sleep again.
    func disableLidClosePrevention(completion: ((Error?) -> Void)? = nil) {
        guard isLidClosePreventionActive || lidWanted else {
            completion?(nil)
            return
        }
        turnLidOff(completion: completion)
    }

    /// Turn off a `disablesleep` setting this app did not create, at the user's request.
    func restoreNormalSleep(completion: ((Error?) -> Void)? = nil) {
        turnLidOff(completion: completion)
    }

    private func turnLidOff(
        expired: Bool = false, isRetry: Bool = false, completion: ((Error?) -> Void)? = nil
    ) {
        lidWanted = false
        lidRequest += 1
        let request = lidRequest
        timers.stopTimer(for: .lid)
        persistence.lidCleanupPending = true

        let sleep = self.sleep
        worker.run({ Self.error { try sleep.setDisableSleep(false) } }) { [weak self] error in
            guard let self, request == self.lidRequest else { return }
            self.lastLidError = error?.localizedDescription
            if let error {
                // Sleep is still disabled: say so, and keep trying.
                self.isLidClosePreventionActive = true
                self.persistence.lidSleepDisabled = true
                self.postLidChange()
                self.scheduleCleanupRetry(request: request)
                if !isRetry { self.onDisableFailed?(error) }
            } else {
                self.markLidOff()
                if expired && !self.isAnyActive { self.onSessionExpired?() }
            }
            completion?(error)
        }
    }

    private func scheduleCleanupRetry(request: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.cleanupRetryDelay) { [weak self] in
            guard let self, request == self.lidRequest, self.persistence.lidCleanupPending else { return }
            self.turnLidOff(isRetry: true)
        }
    }

    private func setLidDeadline(_ deadline: Date?) {
        persistence.lidDeadline = deadline
        guard let deadline else {
            timers.stopTimer(for: .lid)
            return
        }
        timers.startTimer(for: .lid, deadline: deadline) { [weak self] in
            self?.turnLidOff(expired: true)
        }
    }

    private func markLidOff() {
        isLidClosePreventionActive = false
        lidWanted = false
        timers.stopTimer(for: .lid)
        persistence.lidSleepDisabled = false
        persistence.lidDeadline = nil
        persistence.lidCleanupPending = false
        postLidChange()
    }

    // MARK: - Both

    var isAnyActive: Bool { isScreenAwakeActive || isLidClosePreventionActive }

    func disableAll() {
        disableScreenAwake()
        disableLidClosePrevention()
    }

    /// Release everything before the process exits, waiting for pmset to finish.
    func shutDown() {
        disableScreenAwake()
        guard isLidClosePreventionActive || lidWanted || persistence.lidCleanupPending else { return }

        lidRequest += 1
        persistence.lidCleanupPending = true
        let sleep = self.sleep
        if let error = worker.runSync({ Self.error { try sleep.setDisableSleep(false) } }) {
            // The pending flag stays set, so the next launch finishes the job.
            print("[Crackinate] Could not restore normal sleep on quit: \(error.localizedDescription)")
        } else {
            markLidOff()
        }
    }

    // MARK: - State Restoration

    /// Reconcile the real pmset state with what we recorded before the last exit or crash.
    @discardableResult
    func performStateRestoration(now: Date = Date()) -> Restoration {
        // Screen assertions die with the process that made them.
        persistence.screenAwakeEnabled = false

        guard let sleepDisabled = sleep.isSleepDisabled() else { return .unknown }
        guard sleepDisabled else {
            markLidOff()
            return .clean
        }
        guard persistence.lidSleepDisabled || persistence.lidCleanupPending else {
            return .disabledElsewhere
        }

        isLidClosePreventionActive = true
        let deadline = persistence.lidDeadline
        if persistence.lidCleanupPending || (deadline.map { $0 <= now } ?? false) {
            turnLidOff()
            return .turningOff
        }
        lidWanted = true
        setLidDeadline(deadline)
        postLidChange()
        return .resumed
    }

    // MARK: - Private

    private static func error(from work: () throws -> Void) -> Error? {
        do { try work(); return nil } catch { return error }
    }

    private func postScreenChange() {
        NotificationCenter.default.post(
            name: .screenAwakeDidChange, object: NSNumber(value: isScreenAwakeActive))
    }

    private func postLidChange() {
        NotificationCenter.default.post(
            name: .lidClosePreventionDidChange, object: NSNumber(value: isLidClosePreventionActive))
    }
}
