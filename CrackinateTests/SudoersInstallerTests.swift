import XCTest
@testable import Crackinate

/// Checks what would be installed. Never installs or removes the real rule.
final class SudoersInstallerTests: XCTestCase {

    func testRuleAllowsOneUserExactlyTwoCommands() {
        let rule = SudoersInstaller.ruleContent(uid: 501)
            .split(separator: "\n").filter { !$0.hasPrefix("# ") }
        XCTAssertEqual(rule, [
            "#501 ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1",
        ])
    }

    func testRuleIsValidSudoersSyntax() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try SudoersInstaller.ruleContent(uid: 501).write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }

        let visudo = Process()
        visudo.executableURL = URL(fileURLWithPath: "/usr/sbin/visudo")
        visudo.arguments = ["-cf", file.path]
        visudo.standardOutput = FileHandle.nullDevice
        visudo.standardError = FileHandle.nullDevice
        try visudo.run()
        visudo.waitUntilExit()
        XCTAssertEqual(visudo.terminationStatus, 0)
    }

    func testInstallValidatesBeforeCopying() {
        let command = SudoersInstaller.installCommand(source: "/a", destination: "/b")
        XCTAssertTrue(command.hasPrefix("/usr/sbin/visudo -cf '/a' && "))
        XCTAssertTrue(command.hasSuffix("-m 440 -o root -g wheel '/a' '/b'"))
    }
}
