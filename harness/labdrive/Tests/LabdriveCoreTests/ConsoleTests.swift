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

@Test func aPasswordPromptIsNamed() {
    let manager = Console.Window(bundleID: "com.1password.1password", width: 400, height: 458, alpha: 1, layer: 101)
    #expect(problem(windows: [manager]) == "a password prompt is up (1Password)")
    // The manager's own main window is no prompt.
    #expect(problem(windows: [window("com.1password.1password")]) == nil)
    #expect(problem(windows: [window("SecurityAgent"), manager]) == "a password prompt is up (SecurityAgent), a password prompt is up (1Password)")
}

@Test func aFloatingWindowThatHoldsSecureInputIsAPrompt() {
    let agent = Console.Window(bundleID: "com.example.agent", width: 400, height: 300, alpha: 1, layer: 8, pid: 42)
    let terminal = Console.Window(bundleID: "com.example.terminal", width: 800, height: 600, alpha: 1, pid: 43)
    func held(_ pid: Int32) -> String? {
        problem(["kCGSSessionOnConsoleKey": NSNumber(value: true), "kCGSSessionSecureInputPID": NSNumber(value: pid)], windows: [agent, terminal])
    }
    #expect(held(42) == "a password prompt is up (com.example.agent)")
    #expect(held(43) == nil)
}

@Test func aClearConsoleRuns() {
    // Another app's window, and a blocker's window too small to be a dialog.
    #expect(problem(windows: [window("com.apple.finder"), window("com.apple.UserNotificationCenter", side: 28)]) == nil)
}

@Test func aMissingGrantIsNamed() {
    #expect(problem(missing: ["Screen Recording grant"]) == "labdrive.app has no Screen Recording grant")
}
