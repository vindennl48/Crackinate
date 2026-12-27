import Foundation
import ServiceManagement

/// Launch at login and restart after a crash, both through one LaunchAgent.
///
/// Earlier versions also registered an SMAppService login item. That started the app twice at
/// login, and when launchd's copy lost the race it exited, leaving nothing to restart the other.
final class LaunchAgentManager {
    static let shared = LaunchAgentManager()

    private let plistPath: String

    init(plistPath: String = Constants.launchAgentPlistPath) {
        self.plistPath = plistPath
    }

    var isInstalled: Bool { FileManager.default.fileExists(atPath: plistPath) }

    /// Write the LaunchAgent. launchd picks it up at the next login; loading it now would
    /// start a second copy alongside this one.
    func enable(executable: String? = Bundle.main.executablePath) throws {
        guard let executable else { throw CocoaError(.fileNoSuchFile) }
        let data = try PropertyListSerialization.data(
            fromPropertyList: Self.plist(executable: executable), format: .xml, options: 0)
        try FileManager.default.createDirectory(
            atPath: (plistPath as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: plistPath), options: .atomic)
    }

    /// Remove the LaunchAgent. It isn't unloaded, because that would quit this app if launchd started it.
    func disable() throws {
        if isInstalled { try FileManager.default.removeItem(atPath: plistPath) }
    }

    /// Drop the login item registered by earlier versions.
    func removeLegacyLoginItem() {
        guard SMAppService.mainApp.status == .enabled else { return }
        do {
            // Keep launch-at-login working before removing the old mechanism.
            if !isInstalled { try enable() }
            try SMAppService.mainApp.unregister()
        } catch {
            print("[Crackinate] Could not remove old login item: \(error.localizedDescription)")
        }
    }

    /// Point the LaunchAgent at this copy if the one it names is gone.
    /// A development build must not take over from an installed app that still exists.
    func repairPathIfNeeded(executable: String? = Bundle.main.executablePath) {
        guard let data = FileManager.default.contents(atPath: plistPath),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let existing = (plist["ProgramArguments"] as? [String])?.first,
              !FileManager.default.fileExists(atPath: existing) else { return }
        try? enable(executable: executable)
    }

    static func plist(executable: String) -> [String: Any] {
        [
            "Label": Constants.launchAgentLabel,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            // Restart after a crash, but not after a normal quit.
            "KeepAlive": ["SuccessfulExit": false],
            "ThrottleInterval": 5,
        ]
    }
}
