/// What keeps a GUI run off the console, decided from what `Desktop` observes.
public enum Console {
    public struct Window {
        /// Of the owning app: window owner names are localized, bundle ids are not.
        public let bundleID: String
        public let width, height, alpha: Double

        public init(bundleID: String, width: Double, height: Double, alpha: Double) {
            (self.bundleID, self.width, self.height, self.alpha) = (bundleID, width, height, alpha)
        }
    }

    /// Apps whose window on screen means a person has to answer or close it first.
    private static let blockers = [
        "com.apple.UserNotificationCenter": "a system dialog is up (UserNotificationCenter)",
        "com.apple.accessibility.universalAccessAuthWarn": "a system dialog is up (universalAccessAuthWarn)",
        // Any pane: the title is localized and hidden without the Screen Recording grant.
        "com.apple.systempreferences": "a System Settings window is open",
    ]

    /// Why no window can be driven here now, or nil.
    public static func problem(session: [String: Any]?, displayAsleep: Bool, windows: [Window], missingGrants: [String]) -> String? {
        guard let session else { return "no console session" }
        if (session["CGSSessionScreenIsLocked"] as? Int) == 1 { return "the console is locked" }
        guard (session["kCGSSessionOnConsoleKey"] as? Int) == 1 else { return "the session is not on the console" }
        if displayAsleep { return "the display sleeps" }
        for w in windows where w.alpha > 0 && w.width >= 100 && w.height >= 100 {
            if let why = blockers[w.bundleID] { return why }
        }
        return missingGrants.isEmpty ? nil : "labdrive.app has no \(missingGrants.joined(separator: " and no "))"
    }
}
