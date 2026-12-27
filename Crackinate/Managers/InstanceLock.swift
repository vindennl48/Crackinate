import Foundation

/// Ensures only one copy of the app runs per user, wherever it was started from.
/// The kernel grants the lock to exactly one process, even when two start together,
/// and releases it when that process ends for any reason.
final class InstanceLock {
    static let shared = InstanceLock(
        path: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Crackinate/instance.lock").path)

    private let path: String
    private var descriptor: Int32 = -1

    init(path: String) {
        self.path = path
    }

    deinit {
        if descriptor >= 0 { close(descriptor) }
    }

    /// False if another copy holds the lock, or the lock file can't be opened.
    func acquire() -> Bool {
        if descriptor >= 0 { return true }
        try? FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        // O_CLOEXEC: child processes such as pmset must not keep the lock alive.
        let opened = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard opened >= 0 else { return false }
        guard flock(opened, LOCK_EX | LOCK_NB) == 0 else {
            close(opened)
            return false
        }
        descriptor = opened
        return true
    }
}
