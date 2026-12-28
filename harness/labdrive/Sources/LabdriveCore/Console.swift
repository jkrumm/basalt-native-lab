import Foundation

/// What keeps a GUI run off the console, decided from what `Desktop` observes.
public enum Console {
    public struct Window {
        /// Of the owning app: window owner names are localized, bundle ids are not.
        public let bundleID: String
        public let width, height, alpha: Double
        public let layer: Int
        public let pid: Int32

        public init(bundleID: String, width: Double, height: Double, alpha: Double, layer: Int = 0, pid: Int32 = 0) {
            (self.bundleID, self.width, self.height, self.alpha, self.layer, self.pid) = (bundleID, width, height, alpha, layer, pid)
        }
    }

    /// Apps whose window on screen means a person has to answer or close it first. A process without a bundle id is known
    /// by its name.
    private static let blockers = [
        "com.apple.UserNotificationCenter": "a system dialog is up (UserNotificationCenter)",
        "com.apple.accessibility.universalAccessAuthWarn": "a system dialog is up (universalAccessAuthWarn)",
        "com.apple.coreservices.uiagent": "a system dialog is up (CoreServicesUIAgent)",
        "com.apple.SecurityAgent": "a password prompt is up (SecurityAgent)",
        "SecurityAgent": "a password prompt is up (SecurityAgent)",
        "com.apple.LocalAuthentication.UIAgent": "a password prompt is up (LocalAuthentication)",
        "coreautha": "a password prompt is up (LocalAuthentication)",
        // Any pane: the title is localized and hidden without the Screen Recording grant.
        "com.apple.systempreferences": "a System Settings window is open",
    ]

    /// Password managers: their main window is an ordinary one, their authorization prompt floats above the apps.
    private static let floatingPrompts = ["com.1password.1password": "a password prompt is up (1Password)"]

    /// Every dialog and password prompt on screen, or nil. `secureInput` is the process that holds secure keyboard entry:
    /// with a floating window it is a password prompt of a process no list names (a terminal holds it from a normal window).
    public static func prompts(_ windows: [Window], secureInput: Int32? = nil) -> String? {
        var found: [String] = []
        for w in windows where w.alpha > 0 && w.width >= 100 && w.height >= 100 {
            var why = blockers[w.bundleID] ?? (w.layer > 0 ? floatingPrompts[w.bundleID] : nil)
            if why == nil, w.layer > 0, w.pid == secureInput { why = "a password prompt is up (\(w.bundleID))" }
            if let why, !found.contains(why) { found.append(why) }
        }
        return found.isEmpty ? nil : found.joined(separator: ", ")
    }

    /// Why no window can be driven here now, or nil.
    public static func problem(session: [String: Any]?, displayAsleep: Bool, windows: [Window], missingGrants: [String]) -> String? {
        guard let session else { return "no console session" }
        if (session["CGSSessionScreenIsLocked"] as? Int) == 1 { return "the console is locked" }
        guard (session["kCGSSessionOnConsoleKey"] as? Int) == 1 else { return "the session is not on the console" }
        if displayAsleep { return "the display sleeps" }
        let secureInput = (session["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value
        if let why = prompts(windows, secureInput: secureInput) { return why }
        return missingGrants.isEmpty ? nil : "labdrive.app has no \(missingGrants.joined(separator: " and no "))"
    }
}
