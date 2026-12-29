/// Who has to leave the front so that an arm comes forward. A terminal the run was started from stays the active app over an
/// arm's launch: the arm's window then stays behind it, and an arm that presents no hidden frames posts no lab.ready.
public enum Front {
    /// The app the driver hands the front to: with the Finder active, an arm that starts comes forward.
    public static let finder = "com.apple.finder"

    /// Before a launch anything but the Finder leaves; while the arm runs only the app the run was started from, when it
    /// took the front back. Pids, not bundle ids: a run started from an arm's own menu must not send that arm away again.
    public static func leaves(active: Int32?, activeBundleID: String?, starter: Int32?, launching: Bool) -> Bool {
        guard let active, activeBundleID != finder else { return false }
        return launching || active == starter
    }

    /// For input that found the arm without the front: a window can make its app active before it is on screen, so
    /// `prompt` is asked for `ms` more before the loss counts as the arm's. It throws once a dialog or System Settings shows.
    public static func awaitPrompt(_ prompt: () throws -> Void, ms: Double, now: () -> Double, pause: () -> Void) rethrows {
        let deadline = now() + ms
        repeat {
            pause()
            try prompt()
        } while now() < deadline
    }
}
