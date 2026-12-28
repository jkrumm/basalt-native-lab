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

    /// Windows of every layer: a system dialog floats above the normal ones. Only the bundle ids are read; a window with
    /// no bundle id is matched by its process name.
    private static func consoleWindows() -> [Console.Window] {
        onScreen().map { Console.Window(bundleID: $0.owner, width: $0.bounds.width, height: $0.bounds.height, alpha: $0.alpha, layer: $0.layer, pid: $0.pid) }
    }

    /// The dialogs and password prompts on screen now, or nil: asked before an input, a prompt takes keys without being the
    /// active app.
    static func promptCheck() throws {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let secureInput = (session?["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value
        if let why = Console.prompts(consoleWindows(), secureInput: secureInput) { throw LabError.notRun("session: \(why)") }
    }

    /// Asked before an input and by a frame that never came: throws for a prompt on screen, and `lost` of who is in front
    /// when `pid` has not got it. A prompt that shows a moment after it took the front is still reported as one.
    static func holdFront(_ pid: pid_t, lost: (String) -> String) throws {
        try promptCheck()
        guard !isFront(pid) else { return }
        let taker = frontName()
        try Front.awaitPrompt(promptCheck, ms: 2000, now: Clock.now, pause: { Clock.sleep(ms: 50) })
        throw LabError.failed(lost(taker))
    }

    /// Throws unless a mouse event at `point` would land on `pid` or on nothing: no event goes to another process.
    static func clear(_ point: CGPoint, for pid: pid_t, dragging: Bool = false) throws {
        // AppKit counts from the bottom left of the main display.
        let height = CGDisplayBounds(CGMainDisplayID()).height
        let hit = onMain { NSWindow.windowNumber(at: NSPoint(x: point.x, y: height - point.y), belowWindowWithWindowNumber: 0) }
        guard let cover = Cover.taking(UInt32(clamping: hit), in: onScreen(), pid: pid, active: isActive(pid), dragging: dragging) else { return }
        throw LabError.notRun("\(cover.owner) (pid \(cover.pid), window layer \(cover.layer)) covers the point \(Int(point.x)),\(Int(point.y)): no mouse event posted there")
    }

    /// The same, as the check every GUI entry makes before it starts anything.
    static func preflight(capture: Bool = true) throws {
        if let problem = problem(capture: capture) { throw LabError.notRun("session: \(problem)") }
    }

    static func missingGrants() -> [String] {
        (AXIsProcessTrusted() && CGPreflightPostEventAccess() ? [] : ["Accessibility grant"]) + (CGPreflightScreenCaptureAccess() ? [] : ["Screen Recording grant"])
    }

    /// Whether this macOS runs under a hypervisor.
    static var isGuest: Bool {
        var present: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.hv_vmm_present", &present, &size, nil, 0) == 0 && present == 1
    }

    /// Holds the main display at the lanes' refresh until this process ends: the change is this app's only, so the
    /// owner's own setting comes back by itself.
    static func holdRefresh() throws {
        let display = CGMainDisplayID()
        guard let now = CGDisplayCopyDisplayMode(display) else { throw LabError.notRun("the display's mode cannot be read") }
        if Refresh.allows(now.refreshRate) { return }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
        let wrong = "the display runs at \(Int(now.refreshRate.rounded())) Hz, PROTOCOL.md section 4 wants \(Int(Refresh.hz))"
        guard let found = Refresh.pick(current: describe(now), from: modes.map(describe)) else { throw LabError.notRun("\(wrong), and it has no such mode") }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { throw LabError.notRun("\(wrong), and it cannot be changed") }
        guard CGConfigureDisplayWithDisplayMode(config, display, modes[found], nil) == .success else {
            CGCancelDisplayConfiguration(config)
            throw LabError.notRun("\(wrong), and it refused the mode")
        }
        guard CGCompleteDisplayConfiguration(config, .forAppOnly) == .success else { throw LabError.notRun("\(wrong), and it refused the change") }
        let deadline = Clock.now() + 5000
        while !Refresh.allows(CGDisplayCopyDisplayMode(display)?.refreshRate ?? 0) {
            guard Clock.now() < deadline else { throw LabError.notRun("\(wrong), and the change did not take") }
            Clock.sleep(ms: 100)
        }
        // The mode change blanks the panel for a moment.
        Clock.sleep(ms: 2000)
        say("display: held at \(Int(Refresh.hz)) Hz for this command (was \(Int(now.refreshRate.rounded())))")
    }

    private static func describe(_ mode: CGDisplayMode) -> Refresh.Mode {
        Refresh.Mode(width: mode.width, height: mode.height, pixelWidth: mode.pixelWidth, pixelHeight: mode.pixelHeight, hz: mode.refreshRate)
    }

    /// Puts labdrive.app into both lists of System Settings, so the owner only switches it on.
    static func requestGrants() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        _ = CGRequestScreenCaptureAccess()
    }

    /// Normal windows, front to back.
    static func windows() -> [Window] {
        onScreen().filter { $0.layer == 0 && $0.alpha > 0 && $0.bounds.width >= 100 && $0.bounds.height >= 100 }
            .map { Window(id: $0.id, pid: $0.pid, bounds: $0.bounds) }
    }

    /// Every window on screen, any layer, front to back: what can cover an arm's window (`Cover`).
    static func onScreen() -> [ScreenWindow] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard let id = w[kCGWindowNumber as String] as? CGWindowID, let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let rect = w[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: rect)
            else { return nil }
            let app = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
            let owner = app ?? (w[kCGWindowOwnerName as String] as? String) ?? "pid \(pid)"
            return ScreenWindow(id: id, pid: pid, owner: owner, layer: w[kCGWindowLayer as String] as? Int ?? 0,
                                alpha: w[kCGWindowAlpha as String] as? Double ?? 1, bounds: bounds)
        }
    }

    static func mainWindow(of pid: pid_t) -> Window? {
        windows().filter { $0.pid == pid }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    /// Its window on top and its app active. The window alone is not enough: an arm that starts while the Finder is active can
    /// come up on top without becoming active, and the keys then go to the Finder (its Cmd-K opens "Connect to Server").
    static func isFront(_ pid: pid_t) -> Bool { windows().first?.pid == pid && isActive(pid) }

    /// Asked of the app itself: NSWorkspace's answer lags in a process that runs no run loop. No answer is "not active".
    private static func isActive(_ pid: pid_t) -> Bool {
        var value: CFTypeRef?
        let read = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, &value)
        return read == .success && value as? Bool == true
    }

    /// Who is in front instead, for the message of a run that lost it.
    static func frontName() -> String {
        guard let pid = windows().first?.pid else { return "no window" }
        let top = "\(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "an unbundled process") (pid \(pid))"
        return isActive(pid) ? top : "\(top), whose app is not the active one"
    }

    static func bringToFront(_ pid: pid_t) {
        leaveFront(launching: false)
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// The app that was active when this command started, a terminal as a rule. Read first in main.swift.
    static let starter = NSWorkspace.shared.frontmostApplication?.processIdentifier

    /// Hands the front to the Finder when `Front` says so, and returns once it has it. `open` does it: macOS lets a
    /// background process like this one activate nothing by itself.
    static func leaveFront(launching: Bool) {
        let active = NSWorkspace.shared.frontmostApplication
        guard Front.leaves(active: active?.processIdentifier, activeBundleID: active?.bundleIdentifier, starter: starter, launching: launching) else { return }
        do {
            let opened = try runTool(URL(fileURLWithPath: "/usr/bin/open"), ["-b", Front.finder])
            if opened.status != 0 { say("front: open -b \(Front.finder) failed: \(opened.err)") }
        } catch { say("front: cannot run open: \(error)") }
        let deadline = Clock.now() + 2000
        while NSWorkspace.shared.frontmostApplication?.bundleIdentifier != Front.finder, Clock.now() < deadline { Clock.sleep(ms: 20) }
        Clock.sleep(ms: 300)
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

    /// The key that types `c` unmodified on the current keyboard layout, or nil.
    /// On the main thread: asking an event for its characters reads the keyboard's input source, which aborts the process
    /// when AppKit reads it there at the same time.
    private static func layoutCode(_ c: Character) -> CGKeyCode? {
        DispatchQueue.main.sync {
            (0..<128).first { code in
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { return false }
                // A fresh event carries the modifiers held now, and a modifier's own key code makes no key event.
                event.flags = []
                guard let key = NSEvent(cgEvent: event), key.type == .keyDown else { return false }
                return key.characters == String(c)
            }
        }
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
        // A menu does not match its key equivalent on an event with a unicode override, so a command chord carries none:
        // the system reads the character off the key, which therefore has to be the key of the current layout.
        let chord = !key.modifiers.isDisjoint(with: [.cmd, .ctrl])
        var code = key.code
        if chord, let c = key.character {
            guard let found = layoutCode(c) else { throw LabError.failed("no unshifted key types \(c) on this keyboard layout") }
            code = found
        }
        func event(down: Bool) -> CGEvent? {
            let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            e?.flags = flags
            if !chord, let c = key.character {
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

    // Every mouse event names the process it is for, and is refused where another process's window is (`Desktop.clear`).
    // A button's release needs no check of its own: it goes to the window that got the press.

    static func move(to point: CGPoint, on pid: pid_t) throws {
        try Desktop.clear(point, for: pid)
        _ = try mouse(.mouseMoved, point)
    }

    static func rightClick(_ point: CGPoint, on pid: pid_t) throws {
        try Desktop.clear(point, for: pid)
        for type in [CGEventType.rightMouseDown, .rightMouseUp] {
            let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .right)
            e?.flags = []
            e?.setIntegerValueField(.mouseEventClickState, value: 1)
            try post(e)
            Clock.sleep(ms: 20)
        }
    }

    /// Returns when the first button press went down.
    static func click(_ point: CGPoint, clicks: Int, on pid: pid_t) throws -> Double {
        var first: Double?
        for n in 1...clicks {
            try Desktop.clear(point, for: pid)
            let down = try mouse(.leftMouseDown, point, clicks: n)
            first = first ?? down
            Clock.sleep(ms: 20)
            _ = try mouse(.leftMouseUp, point, clicks: n)
            if n < clicks { Clock.sleep(ms: 60) }
        }
        return first ?? Clock.now()
    }

    /// Press, move over 0.4 s, hold, release: slow enough for a system drag session to begin and to find its target.
    static func drag(from: CGPoint, to: CGPoint, on pid: pid_t) throws -> Double {
        try Desktop.clear(from, for: pid)
        try Desktop.clear(to, for: pid)
        var last = from, checked = Clock.now()
        let start = try mouse(.leftMouseDown, from, clicks: 1)
        Clock.sleep(ms: 150)
        let steps = 48
        for i in 1...steps {
            let f = Double(i) / Double(steps)
            let next = CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f)
            if Clock.now() - checked >= coverAgeMs || i == steps {
                do { try Desktop.clear(next, for: pid, dragging: true) } catch {
                    // Let go where the path was last clear: the button must not stay down.
                    _ = try mouse(.leftMouseUp, last, clicks: 1)
                    throw error
                }
                checked = Clock.now()
            }
            _ = try mouse(.leftMouseDragged, next, clicks: 1)
            last = next
            Clock.sleep(ms: 400 / Double(steps))
        }
        Clock.sleep(ms: 200)
        _ = try mouse(.leftMouseUp, to, clicks: 1)
        return start
    }

    enum WheelPhase: Int64 { case began = 1, changed = 2, ended = 4 }

    /// How old a look at the window list may be for events that follow each other: reading it for each of 240 wheel events
    /// a second would load the window server under the scroll being timed.
    private static let coverAgeMs = 50.0
    private static var wheelChecked = -Double.infinity

    /// One trackpad-like wheel event; positive scrolls the content on (down).
    static func wheel(_ points: Int32, at: CGPoint, phase: WheelPhase, on pid: pid_t) throws {
        if phase == .began || Clock.now() - wheelChecked >= coverAgeMs {
            try Desktop.clear(at, for: pid)
            wheelChecked = Clock.now()
        }
        let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: -points, wheel2: 0, wheel3: 0)
        e?.flags = []
        e?.location = at
        e?.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase.rawValue)
        try post(e)
    }
}
