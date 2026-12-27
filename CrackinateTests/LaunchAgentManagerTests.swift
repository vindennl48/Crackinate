import XCTest
@testable import Crackinate

final class LaunchAgentManagerTests: XCTestCase {
    private var directory: URL!
    private var path: String { directory.appendingPathComponent("agent.plist").path }
    private var agent: LaunchAgentManager { LaunchAgentManager(plistPath: path) }

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func installedExecutable() throws -> String? {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return (plist?["ProgramArguments"] as? [String])?.first
    }

    func testEnableAndDisable() throws {
        try agent.enable(executable: "/bin/ls")
        XCTAssertEqual(try installedExecutable(), "/bin/ls")
        try agent.disable()
        XCTAssertFalse(agent.isInstalled)
        XCTAssertNoThrow(try agent.disable())
    }

    func testRestartsAfterCrashOnly() {
        let keepAlive = LaunchAgentManager.plist(executable: "/x")["KeepAlive"] as? [String: Bool]
        XCTAssertEqual(keepAlive, ["SuccessfulExit": false])
    }

    func testRepairOnlyWhenTheOldAppIsGone() throws {
        try agent.enable(executable: "/bin/ls")
        agent.repairPathIfNeeded(executable: "/bin/cat")
        XCTAssertEqual(try installedExecutable(), "/bin/ls")

        try agent.enable(executable: "/nonexistent/Crackinate")
        agent.repairPathIfNeeded(executable: "/bin/cat")
        XCTAssertEqual(try installedExecutable(), "/bin/cat")
    }
}
