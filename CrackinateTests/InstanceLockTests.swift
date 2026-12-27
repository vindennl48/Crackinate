import XCTest
@testable import Crackinate

final class InstanceLockTests: XCTestCase {
    func testOnlyOneHolderUntilReleased() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("instance.lock").path

        var first: InstanceLock? = InstanceLock(path: path)
        let second = InstanceLock(path: path)
        XCTAssertEqual(first?.acquire(), true)
        XCTAssertEqual(first?.acquire(), true, "asking again is harmless")
        XCTAssertFalse(second.acquire())

        first = nil
        XCTAssertTrue(second.acquire())
    }
}
