import Foundation
import Testing

@testable import LabdriveCore

@Test func aSecondRunIsRefusedUntilTheFirstEnds() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("lock-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: file) }
    var first: RunLock? = try RunLock(file: file)
    #expect(throws: LabError.notRun("another labdrive run holds this machine (pid \(getpid()))")) { _ = try RunLock(file: file) }
    _ = first
    first = nil
    _ = try RunLock(file: file)
}
