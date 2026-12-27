import Foundation

enum PmsetError: Error, LocalizedError {
    case requiresSudoers
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .requiresSudoers:
            return "Root privileges required. Run the one-time setup to enable lid-close sleep prevention."
        case .commandFailed(let detail):
            return "pmset command failed: \(detail)"
        }
    }
}

/// Reads and changes the system-wide `disablesleep` setting.
/// A protocol so tests never touch the real one.
protocol SleepControlling {
    /// `nil` means the setting could not be read — never treat that as "off".
    func isSleepDisabled() -> Bool?
    /// Returns only once the change has been confirmed; throws otherwise.
    func setDisableSleep(_ disable: Bool) throws
}

/// The real implementation, backed by `/usr/bin/pmset`. Blocking: call it off the main thread.
struct PmsetController: SleepControlling {
    private static let pmsetPath = "/usr/bin/pmset"
    private static let sudoPath = "/usr/bin/sudo"

    func isSleepDisabled() -> Bool? {
        guard let result = try? Self.run(Self.pmsetPath, ["-g", "live"]), result.status == 0 else {
            return nil
        }
        return Self.parseSleepDisabled(from: result.output)
    }

    func setDisableSleep(_ disable: Bool) throws {
        // -n: fail instead of prompting when the sudoers rule is missing.
        let result = try Self.run(
            Self.sudoPath, ["-n", Self.pmsetPath, "-a", "disablesleep", disable ? "1" : "0"]
        )
        guard result.status == 0 else {
            if !SudoersInstaller.shared.isInstalled() { throw PmsetError.requiresSudoers }
            throw PmsetError.commandFailed(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // The setting can take a moment to show up.
        for attempt in 0..<10 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.1) }
            if isSleepDisabled() == disable { return }
        }
        throw PmsetError.commandFailed("the setting did not change")
    }

    /// Parse the "SleepDisabled  1" line from `pmset -g live` output.
    static func parseSleepDisabled(from output: String) -> Bool {
        for line in output.components(separatedBy: .newlines) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.first == "SleepDisabled" { return parts.last == "1" }
        }
        return false
    }

    private static func run(_ executable: String, _ arguments: [String]) throws -> (status: Int32, output: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        try task.run()
        // Drain before waiting, so a full pipe can't deadlock us.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return (task.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

/// Runs blocking pmset work in order, off the main thread, and reports back on main.
class LidWorker {
    private let queue = DispatchQueue(label: "com.crackinate.pmset", qos: .userInitiated)

    func run(_ work: @escaping () -> Error?, then done: @escaping (Error?) -> Void) {
        queue.async {
            let error = work()
            DispatchQueue.main.async { done(error) }
        }
    }

    /// Waits for queued work, then runs `work`. For app termination only.
    func runSync(_ work: () -> Error?) -> Error? {
        queue.sync(execute: work)
    }
}
