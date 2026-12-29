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
        let app = AXTree.application(pid)
        switch step {
        case .tree:
            // Windows, sheets, popovers and an open context menu; the menu bar is `menu`.
            var budget = 4000
            for child in AXTree.elements(app, kAXChildrenAttribute) where AXTree.string(child, kAXRoleAttribute) != "AXMenuBar" {
                dump(child, depth: 0, budget: &budget)
            }
            return
        case .menu:
            var budget = 4000
            guard let bar = AXTree.attribute(app, kAXMenuBarAttribute) else { throw LabError.failed("\(bundleID) shows no menu bar") }
            // The first item is the system's Apple menu.
            for item in AXTree.elements(bar as! AXUIElement, kAXChildrenAttribute).dropFirst() { dump(item, depth: 0, budget: &budget) }
            return
        default: break
        }
        // Events go to whatever is in front, so the app has to be. The Notification Center never is: its banners float,
        // so it takes a click alone, and only on a point that is its own.
        if bundleID == Walk.notificationCenter {
            guard case let .click(x, y, _, _) = step else { throw LabError.usage("the Notification Center takes tree and click only") }
            guard owner(x: x, y: y) == pid else { throw LabError.failed("the point is not on the Notification Center") }
        } else {
            if !Desktop.isFront(pid) {
                Desktop.bringToFront(pid)
                Clock.sleep(ms: 300)
            }
            guard Desktop.isFront(pid) else { throw LabError.failed("\(bundleID) is not frontmost, \(Desktop.frontName()) is") }
        }
        switch step {
        case let .click(x, y, right, count):
            let at = CGPoint(x: x, y: y)
            try Input.move(to: at, on: pid)
            Clock.sleep(ms: 50)
            if right { try Input.rightClick(at, on: pid) } else { _ = try Input.click(at, clicks: count, on: pid) }
        case let .key(keys):
            for key in keys {
                try Desktop.promptCheck()
                guard Desktop.isFront(pid) else { throw LabError.failed("\(bundleID) lost the front to \(Desktop.frontName()) while pressing keys") }
                _ = try Input.key(key)
                Clock.sleep(ms: 150)
            }
        case let .type(text):
            for c in text {
                try Desktop.promptCheck()
                guard Desktop.isFront(pid) else { throw LabError.failed("\(bundleID) lost the front to \(Desktop.frontName()) while typing") }
                _ = try Input.key(KeyCombo(typing: c))
                Clock.sleep(ms: 40)
            }
        case let .drag(x1, y1, x2, y2):
            _ = try Input.drag(from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), on: pid)
        case let .scroll(x, y, points):
            let at = CGPoint(x: x, y: y)
            try Input.move(to: at, on: pid)
            try Input.wheel(0, at: at, phase: .began, on: pid)
            for _ in 0..<10 {
                try Input.wheel(Int32(points / 10), at: at, phase: .changed, on: pid)
                Clock.sleep(ms: 16)
            }
            try Input.wheel(0, at: at, phase: .ended, on: pid)
        case .tree, .menu: break
        }
    }

    /// The process whose element is at a screen point.
    private static func owner(x: Double, y: Double) -> pid_t? {
        var element: AXUIElement?
        var pid: pid_t = 0
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(x), Float(y), &element) == .success,
              let element, AXUIElementGetPid(element, &pid) == .success else { return nil }
        return pid
    }

    /// One line per element: role, names, value, state, key equivalent and the centre to click.
    private static func dump(_ element: AXUIElement, depth: Int, budget: inout Int) {
        guard budget > 0, depth < 60 else { return }
        budget -= 1
        var line = String(repeating: "  ", count: depth) + AXTree.string(element, kAXRoleAttribute)
        for name in [kAXTitleAttribute, kAXDescriptionAttribute] {
            let text = AXTree.string(element, name).replacingOccurrences(of: "\n", with: " ")
            if !text.isEmpty { line += " \"\(text.prefix(80))\"" }
        }
        if let value = AXTree.attribute(element, kAXValueAttribute), !"\(value)".isEmpty { line += " =\("\(value)".prefix(80))" }
        if (AXTree.attribute(element, kAXEnabledAttribute) as? Bool) == false { line += " disabled" }
        if (AXTree.attribute(element, kAXSelectedAttribute) as? Bool) == true { line += " selected" }
        if (AXTree.attribute(element, kAXFocusedAttribute) as? Bool) == true { line += " focused" }
        if let char = AXTree.attribute(element, kAXMenuItemCmdCharAttribute) as? String, !char.isEmpty {
            // The mask of the Carbon menu: 1 shift, 2 option, 4 control, 8 no command.
            let mask = AXTree.attribute(element, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0
            let held = [mask & 8 == 0 ? "cmd+" : "", mask & 4 != 0 ? "ctrl+" : "", mask & 2 != 0 ? "alt+" : "", mask & 1 != 0 ? "shift+" : ""]
            line += " key=\(held.joined())\(char)"
        }
        let frame = AXTree.frame(element)
        if frame.width > 0, frame.height > 0 { line += " @\(Int(frame.midX)),\(Int(frame.midY)) \(Int(frame.width))x\(Int(frame.height))" }
        say(line)
        for child in AXTree.elements(element, kAXChildrenAttribute) { dump(child, depth: depth + 1, budget: &budget) }
    }
}
