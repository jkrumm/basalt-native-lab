import Foundation
import Testing
@testable import LabdriveCore

private func problem(_ session: [String: Any]? = ["kCGSSessionOnConsoleKey": NSNumber(value: true)],
                     windows: [Console.Window] = [], missing: [String] = []) -> String? {
    Console.problem(session: session, displayAsleep: false, windows: windows, missingGrants: missing)
}

private func window(_ bundleID: String, side: Double = 400) -> Console.Window {
    Console.Window(bundleID: bundleID, width: side, height: side, alpha: 1)
}

@Test func aLockedConsoleIsNamed() {
    let locked: [String: Any] = ["CGSSessionScreenIsLocked": NSNumber(value: true), "kCGSSessionOnConsoleKey": NSNumber(value: true)]
    #expect(problem(locked) == "the console is locked")
    #expect(problem(nil) == "no console session")
}

@Test func aDialogOrSettingsWindowIsNamed() {
    #expect(problem(windows: [window("com.apple.UserNotificationCenter")]) == "a system dialog is up (UserNotificationCenter)")
    #expect(problem(windows: [window("com.apple.systempreferences")]) == "a System Settings window is open")
}

@Test func aClearConsoleRuns() {
    // Another app's window, and a blocker's window too small to be a dialog.
    #expect(problem(windows: [window("com.apple.finder"), window("com.apple.UserNotificationCenter", side: 28)]) == nil)
}

@Test func aMissingGrantIsNamed() {
    #expect(problem(missing: ["Screen Recording grant"]) == "labdrive.app has no Screen Recording grant")
}
