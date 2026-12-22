import AppKit
import ApplicationServices
import LabdriveCore

/// The console session, the grants and the windows on it.
enum Desktop {
    struct Window {
        let id: CGWindowID
        let pid: pid_t
        /// Global points, origin top left of the main display: the space CGEvent uses.
        let bounds: CGRect
    }

    /// Why no window can be driven here now, or nil. Observed only: nothing here locks, unlocks or wakes a display.
    static func problem(capture: Bool = true) -> String? {
        // Reading the accessibility tree needs no screen capture.
        Console.problem(session: CGSessionCopyCurrentDictionary() as? [String: Any], displayAsleep: CGDisplayIsAsleep(CGMainDisplayID()) != 0,
                        windows: consoleWindows(), missingGrants: missingGrants().filter { capture || $0 != "Screen Recording grant" })
    }

    /// Windows of every layer: a system dialog floats above the normal ones.
    private static func consoleWindows() -> [Console.Window] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
                  let rect = w[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: rect)
            else { return nil }
            return Console.Window(bundleID: id, width: bounds.width, height: bounds.height, alpha: w[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }

    /// The same, as the check every GUI entry makes before it starts anything.
    static func preflight(capture: Bool = true) throws {
        if let problem = problem(capture: capture) { throw LabError.notRun("session: \(problem)") }
    }

    static func missingGrants() -> [String] {
        (AXIsProcessTrusted() && CGPreflightPostEventAccess() ? [] : ["Accessibility grant"]) + (CGPreflightScreenCaptureAccess() ? [] : ["Screen Recording grant"])
    }

    /// Puts labdrive.app into both lists of System Settings, so the owner only switches it on.
    static func requestGrants() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        _ = CGRequestScreenCaptureAccess()
    }

    /// Normal windows, front to back.
    static func windows() -> [Window] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = w[kCGWindowNumber as String] as? CGWindowID, let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let rect = w[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: rect),
                  bounds.width >= 100, bounds.height >= 100
            else { return nil }
            return Window(id: id, pid: pid, bounds: bounds)
        }
    }

    static func mainWindow(of pid: pid_t) -> Window? {
        windows().filter { $0.pid == pid }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    static func isFront(_ pid: pid_t) -> Bool { windows().first?.pid == pid }

    /// Who is in front instead, for the message of a run that lost it.
    static func frontName() -> String {
        guard let pid = windows().first?.pid else { return "no window" }
        return "\(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "an unbundled process") (pid \(pid))"
    }

    static func bringToFront(_ pid: pid_t) {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }
}

/// CGEvents on the HID tap, each stamped when posted.
enum Input {
    private static let source = CGEventSource(stateID: .hidSystemState)

    @discardableResult
    private static func post(_ event: CGEvent?) throws -> Double {
        guard let event else { throw LabError.failed("cannot make an input event") }
        let stamp = Clock.now()
        event.post(tap: .cghidEventTap)
        return stamp
    }

    /// Returns when the key went down.
    static func key(_ key: KeyCombo) throws -> Double {
        var flags: CGEventFlags = []
        for m in key.modifiers {
            switch m {
            case .cmd: flags.insert(.maskCommand)
            case .shift: flags.insert(.maskShift)
            case .alt: flags.insert(.maskAlternate)
            case .ctrl: flags.insert(.maskControl)
            }
        }
        func event(down: Bool) -> CGEvent? {
            let e = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: down)
            e?.flags = flags
            if let c = key.character {
                let units = Array(String(c).utf16)
                e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            return e
        }
        let stamp = try post(event(down: true))
        try post(event(down: false))
        return stamp
    }

    private static func mouse(_ type: CGEventType, _ at: CGPoint, clicks: Int = 0) throws -> Double {
        let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: at, mouseButton: .left)
        e?.flags = []
        if clicks > 0 { e?.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        return try post(e)
    }

    static func move(to point: CGPoint) throws { _ = try mouse(.mouseMoved, point) }

    /// Returns when the first button press went down.
    static func click(_ point: CGPoint, clicks: Int) throws -> Double {
        var first: Double?
        for n in 1...clicks {
            let down = try mouse(.leftMouseDown, point, clicks: n)
            first = first ?? down
            Clock.sleep(ms: 20)
            _ = try mouse(.leftMouseUp, point, clicks: n)
            if n < clicks { Clock.sleep(ms: 60) }
        }
        return first ?? Clock.now()
    }

    /// Press, move over 0.4 s, hold, release: slow enough for a system drag session to begin and to find its target.
    static func drag(from: CGPoint, to: CGPoint) throws -> Double {
        let start = try mouse(.leftMouseDown, from, clicks: 1)
        Clock.sleep(ms: 150)
        let steps = 48
        for i in 1...steps {
            let f = Double(i) / Double(steps)
            _ = try mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f), clicks: 1)
            Clock.sleep(ms: 400 / Double(steps))
        }
        Clock.sleep(ms: 200)
        _ = try mouse(.leftMouseUp, to, clicks: 1)
        return start
    }

    enum WheelPhase: Int64 { case began = 1, changed = 2, ended = 4 }

    /// One trackpad-like wheel event; positive scrolls the content on (down).
    static func wheel(_ points: Int32, at: CGPoint, phase: WheelPhase) throws {
        let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: -points, wheel2: 0, wheel3: 0)
        e?.flags = []
        e?.location = at
        e?.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase.rawValue)
        try post(e)
    }
}
