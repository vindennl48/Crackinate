import Foundation

/// Manages the one-time installation of a passwordless sudoers rule for pmset.
final class SudoersInstaller {
    static let shared = SudoersInstaller()
    private init() {}

    func isInstalled() -> Bool {
        FileManager.default.fileExists(atPath: Constants.sudoersPath)
    }

    /// Lets one user run exactly two commands as root: sleep on, and sleep off.
    static func ruleContent(uid: uid_t) -> String {
        """
        # Crackinate — passwordless pmset for lid-close sleep toggle
        #\(uid) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1

        """
    }

    /// Checks the syntax first: a broken file in /etc/sudoers.d can break sudo itself.
    static func installCommand(source: String, destination: String) -> String {
        "/usr/sbin/visudo -cf '\(source)' && /usr/bin/install -m 440 -o root -g wheel '\(source)' '\(destination)'"
    }

    /// Install the rule. Shows the macOS administrator prompt.
    func install() throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("crackinate-sudoers-\(UUID().uuidString)")
        try Self.ruleContent(uid: getuid()).write(to: temp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: temp) }

        let command = Self.installCommand(source: temp.path, destination: Constants.sudoersPath)
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(command)\" with administrator privileges")?
            .executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String ?? "\(error)"
            throw NSError(domain: "SudoersInstall", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }
}
