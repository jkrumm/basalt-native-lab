import AppKit
import ApplicationServices
import LabdriveCore

/// `labdrive walk <bundle-id> <step>`: one hand step on a lab app that is already open.
enum WalkRun {
    static func run(_ bundleID: String, _ step: Walk) throws {
        guard Walk.allows(bundleID) else { throw LabError.usage("walk drives the lab's apps and the Notification Center only") }
        try Desktop.preflight(capture: false)
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
            throw LabError.notRun("\(bundleID) is not running")
        }
        let pid = running.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        // Chromium builds its tree only for a client that asks.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetMessagingTimeout(app, 5)
        switch step {
        case .tree:
            // Windows, sheets, popovers and an open context menu; the menu bar is `menu`.
            var budget = 4000
            for child in elements(app, kAXChildrenAttribute) where string(child, kAXRoleAttribute) != "AXMenuBar" {
                dump(child, depth: 0, budget: &budget)
            }
            return
        case .menu:
            var budget = 4000
            guard let bar = attribute(app, kAXMenuBarAttribute) else { throw LabError.failed("\(bundleID) shows no menu bar") }
            // The first item is the system's Apple menu.
            for item in elements(bar as! AXUIElement, kAXChildrenAttribute).dropFirst() { dump(item, depth: 0, budget: &budget) }
            return
        default: break
        }
        // Events go to whatever is in front, so the app has to be. The Notification Center never is: its banners float.
        if bundleID != Walk.notificationCenter {
            if !Desktop.isFront(pid) {
                Desktop.bringToFront(pid)
                Clock.sleep(ms: 300)
            }
            guard Desktop.isFront(pid) else { throw LabError.failed("\(bundleID) is not frontmost, \(Desktop.frontName()) is") }
        }
        switch step {
        case let .click(x, y, right, count):
            let at = CGPoint(x: x, y: y)
            try Input.move(to: at)
            Clock.sleep(ms: 50)
            if right { try Input.rightClick(at) } else { _ = try Input.click(at, clicks: count) }
        case let .key(keys):
            for key in keys {
                _ = try Input.key(key)
                Clock.sleep(ms: 150)
            }
        case let .type(text):
            for c in text {
                _ = try Input.key(KeyCombo(typing: c))
                Clock.sleep(ms: 40)
            }
        case let .drag(x1, y1, x2, y2):
            _ = try Input.drag(from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2))
        case let .scroll(x, y, points):
            let at = CGPoint(x: x, y: y)
            try Input.move(to: at)
            try Input.wheel(0, at: at, phase: .began)
            for _ in 0..<10 {
                try Input.wheel(Int32(points / 10), at: at, phase: .changed)
                Clock.sleep(ms: 16)
            }
            try Input.wheel(0, at: at, phase: .ended)
        case .tree, .menu: break
        }
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
        attribute(element, name) as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String {
        (attribute(element, name) as? String)?.replacingOccurrences(of: "\n", with: " ") ?? ""
    }

    /// One line per element: role, names, value, state, key equivalent and the centre to click.
    private static func dump(_ element: AXUIElement, depth: Int, budget: inout Int) {
        guard budget > 0, depth < 60 else { return }
        budget -= 1
        var line = String(repeating: "  ", count: depth) + string(element, kAXRoleAttribute)
        for name in [kAXTitleAttribute, kAXDescriptionAttribute] {
            let text = string(element, name)
            if !text.isEmpty { line += " \"\(text.prefix(80))\"" }
        }
        if let value = attribute(element, kAXValueAttribute), !"\(value)".isEmpty { line += " =\("\(value)".prefix(80))" }
        if (attribute(element, kAXEnabledAttribute) as? Bool) == false { line += " disabled" }
        if (attribute(element, kAXSelectedAttribute) as? Bool) == true { line += " selected" }
        if (attribute(element, kAXFocusedAttribute) as? Bool) == true { line += " focused" }
        if let char = attribute(element, kAXMenuItemCmdCharAttribute) as? String, !char.isEmpty {
            // The mask of the Carbon menu: 1 shift, 2 option, 4 control, 8 no command.
            let mask = attribute(element, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0
            let held = [mask & 8 == 0 ? "cmd+" : "", mask & 4 != 0 ? "ctrl+" : "", mask & 2 != 0 ? "alt+" : "", mask & 1 != 0 ? "shift+" : ""]
            line += " key=\(held.joined())\(char)"
        }
        var origin = CGPoint.zero, size = CGSize.zero
        if let p = attribute(element, kAXPositionAttribute) { AXValueGetValue(p as! AXValue, .cgPoint, &origin) }
        if let s = attribute(element, kAXSizeAttribute) { AXValueGetValue(s as! AXValue, .cgSize, &size) }
        if size.width > 0, size.height > 0 {
            line += " @\(Int(origin.x + size.width / 2)),\(Int(origin.y + size.height / 2)) \(Int(size.width))x\(Int(size.height))"
        }
        say(line)
        for child in elements(element, kAXChildrenAttribute) { dump(child, depth: depth + 1, budget: &budget) }
    }
}
