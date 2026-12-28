import CoreGraphics

/// A window on screen as the window list reports it, front to back.
public struct ScreenWindow: Equatable, Sendable {
    public let id: UInt32
    public let pid: Int32
    /// The owning app's bundle id, else its name: for a message only.
    public let owner: String
    public let layer: Int
    public let alpha: Double
    /// Global points, origin top left of the main display.
    public let bounds: CGRect

    public init(id: UInt32, pid: Int32, owner: String, layer: Int, alpha: Double, bounds: CGRect) {
        (self.id, self.pid, self.owner, self.layer, self.alpha, self.bounds) = (id, pid, owner, layer, alpha, bounds)
    }
}

/// What covers an arm's window in a snap: a window in front of it, or on a higher layer such as the menu bar, a banner or the Dock.
/// Such a window would be in the frame, so the frame fails.
public enum Cover {
    /// The first visible window that overlaps `arm`'s frame and is in front of it or on a higher layer, or nil. Another app's
    /// window, the arm's own sheet or popover, the menu bar and a banner all count. Windows of `ownPID` (the backdrop) never do, nor
    /// the Dock's window over the whole `display`. Nil too when `arm` is not in `front`: the caller checks that first.
    public static func over(_ arm: ScreenWindow, in front: [ScreenWindow], ownPID: Int32, display: CGRect) -> ScreenWindow? {
        guard let index = front.firstIndex(where: { $0.id == arm.id }) else { return nil }
        for (i, window) in front.enumerated() where (i < index || window.layer > arm.layer) && window.pid != ownPID {
            if isDockOverlay(window, display: display) { continue }
            if window.alpha > 0 && overlaps(window.bounds, arm.bounds) { return window }
        }
        return nil
    }

    /// The window of another process than `pid` that takes a mouse event at a point, or nil. `hit` is the window AppKit
    /// names for that point (0 for none): it looks through the windows that let clicks pass, as the overlays of the
    /// Notification Center and the Dock over the whole display do, which their bounds in the list do not tell. A window the
    /// list does not know counts as another's. The menu bar belongs to the window server and shows the menus of the active
    /// app, so it is that app's. While a button is held (`dragging`), the drag image under the pointer is no cover.
    public static func taking(_ hit: UInt32, in windows: [ScreenWindow], pid: Int32, active: Bool, dragging: Bool = false) -> ScreenWindow? {
        guard hit != 0 else { return nil }
        guard let window = windows.first(where: { $0.id == hit }) else {
            return ScreenWindow(id: hit, pid: 0, owner: "a window the list does not show", layer: 0, alpha: 1, bounds: .zero)
        }
        if window.pid == pid { return nil }
        if active, window.owner == "Window Server", window.layer == Int(CGWindowLevelForKey(.mainMenuWindow)) { return nil }
        if dragging, window.layer == Int(CGWindowLevelForKey(.draggingWindow)) { return nil }
        return window
    }

    /// The Dock keeps one window over the whole display, for its hot corners, that draws nothing: a frame of the display shows
    /// no Dock there. A Dock window of any other size is its bar or a menu and counts.
    static func isDockOverlay(_ window: ScreenWindow, display: CGRect) -> Bool {
        window.owner == "com.apple.dock" && window.bounds == display
    }

    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let common = a.intersection(b)
        return !common.isNull && !common.isEmpty
    }
}

/// The neutral that a snap's backdrop shows behind the arm: the same for every arm, light for the light scheme and dark for the dark one.
public enum Neutral {
    /// A gray level from 0 (black) to 1 (white), or nil for a scheme that is neither.
    public static func gray(scheme: String) -> Double? {
        if scheme == "light" { return 1.0 }
        if scheme == "dark" { return 0.10 }
        return nil
    }
}
