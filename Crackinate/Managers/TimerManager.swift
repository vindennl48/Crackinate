import Foundation

/// The two independent keep-awake modes. Each has its own timer.
enum KeepAwakeMode: CaseIterable {
    case screen
    case lid
}

/// One countdown per keep-awake mode. Main thread only.
final class TimerManager {
    static let shared = TimerManager()
    init() {}

    private struct Entry {
        let deadline: Date
        let timer: Timer
        let onExpiry: () -> Void
    }

    private var entries: [KeepAwakeMode: Entry] = [:]

    var isTimerActive: Bool { !entries.isEmpty }

    /// The next deadline across both modes.
    var nextDeadline: Date? { entries.values.map(\.deadline).min() }

    /// Seconds until the next deadline. nil when no timer is active.
    var remainingTime: TimeInterval? {
        nextDeadline.map { max(0, $0.timeIntervalSinceNow) }
    }

    func deadline(for mode: KeepAwakeMode) -> Date? { entries[mode]?.deadline }

    /// Start (or restart) one mode's timer. The other mode's timer is unaffected.
    func startTimer(for mode: KeepAwakeMode, deadline: Date, onExpiry: @escaping () -> Void) {
        stopTimer(for: mode)
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            self?.expire(mode)
        }
        entries[mode] = Entry(deadline: deadline, timer: timer, onExpiry: onExpiry)
        RunLoop.main.add(timer, forMode: .common)
    }

    /// Cancel one mode's timer without calling its expiry callback.
    func stopTimer(for mode: KeepAwakeMode) {
        entries.removeValue(forKey: mode)?.timer.invalidate()
    }

    /// Fire anything already past its deadline. Run-loop timers can pause while the Mac sleeps.
    func expireOverdue(now: Date = Date()) {
        for mode in KeepAwakeMode.allCases {
            if let entry = entries[mode], entry.deadline <= now { expire(mode) }
        }
    }

    private func expire(_ mode: KeepAwakeMode) {
        guard let entry = entries.removeValue(forKey: mode) else { return }
        entry.timer.invalidate()
        entry.onExpiry()
    }
}
