import AppKit
import ApplicationServices
import LabdriveCore

/// The Mac side of the a11y walker: an app's main window as A11yNodes, read through NSAccessibility.
enum AXTree {
    private static let limit = 40_000

    /// The main window, or nil while the app exposes none.
    static func window(of pid: pid_t) -> A11yNode? {
        let app = application(pid)
        // A locked console answers with the application element in place of its windows.
        let windows = elements(app, kAXWindowsAttribute).filter { string($0, kAXRoleAttribute) == "AXWindow" }
        guard let main = windows.max(by: { area($0) < area($1) }) else { return nil }
        var budget = limit
        return node(main, depth: 0, budget: &budget)
    }

    /// An app's element, asked for its whole tree.
    static func application(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        // Chromium builds its tree only for a client that asks; WebKit and AppKit answer anyway.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        AXUIElementSetMessagingTimeout(app, 5)
        return app
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    static func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
        attribute(element, name) as? [AXUIElement] ?? []
    }

    static func string(_ element: AXUIElement, _ name: String) -> String {
        (attribute(element, name) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func frame(_ element: AXUIElement) -> CGRect {
        var origin = CGPoint.zero, size = CGSize.zero
        if let p = attribute(element, kAXPositionAttribute) { AXValueGetValue(p as! AXValue, .cgPoint, &origin) }
        if let s = attribute(element, kAXSizeAttribute) { AXValueGetValue(s as! AXValue, .cgSize, &size) }
        return CGRect(origin: origin, size: size)
    }

    private static func area(_ element: AXUIElement) -> CGFloat {
        let f = frame(element)
        return f.width * f.height
    }

    private static func role(_ role: String, _ subrole: String) -> A11yRole {
        if subrole == "AXSwitch" || subrole == "AXToggle" { return .toggle }
        if subrole == "AXTabButton" { return .tab }
        if subrole == "AXOutlineRow" { return .row }
        switch role {
        case "AXWindow": return .window
        case "AXButton", "AXDisclosureTriangle": return .button
        case "AXLink": return .link
        case "AXCheckBox": return .checkbox
        case "AXRadioButton": return .radio
        case "AXPopUpButton", "AXMenuButton", "AXComboBox": return .popup
        case "AXSlider", "AXIncrementor": return .slider
        case "AXTextField", "AXTextArea": return .textField
        case "AXImage": return .image
        case "AXHeading": return .heading
        case "AXStaticText": return .text
        case "AXRow": return .row
        case "AXCell": return .cell
        case "AXMenuItem": return .menuItem
        case "AXList", "AXTable": return .list
        case "AXTabGroup": return .tabBar
        case "AXRadioGroup": return .radioGroup
        case "AXOutline": return .outline
        case "AXGroup", "AXSplitGroup", "AXToolbar", "AXLayoutArea": return .group
        case "AXWebArea": return .webArea
        case "AXScrollArea": return .scrollArea
        default: return .other
        }
    }

    /// The window's own buttons, its title and the scroll bars are the system's, not the arm's.
    private static func isSystem(_ role: String, _ subrole: String) -> Bool {
        ["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"].contains(subrole) || role == "AXScrollBar"
    }

    private static func node(_ element: AXUIElement, parent: String = "", depth: Int, budget: inout Int) -> A11yNode {
        budget -= 1
        let axRole = string(element, kAXRoleAttribute), subrole = string(element, kAXSubroleAttribute)
        var kind = role(axRole, subrole)
        var actions: CFArray?
        AXUIElementCopyActionNames(element, &actions)
        let pressable = (actions as? [String])?.contains(kAXPressAction) ?? false
        var label = string(element, kAXDescriptionAttribute)
        if label.isEmpty { label = string(element, kAXTitleAttribute) }
        if label.isEmpty, let by = attribute(element, kAXTitleUIElementAttribute) {
            label = string(by as! AXUIElement, kAXValueAttribute)
        }
        if label.isEmpty, kind == .textField { label = string(element, kAXPlaceholderValueAttribute) }
        let raw = attribute(element, kAXValueAttribute)
        let value = raw.map { "\($0)" }
        if label.isEmpty, kind == .text { label = value ?? "" }
        // A web list's option reaches macOS as static text with its place in the set: it is the list's item, as a row is.
        // WebKit gives plain text a position too, so only a pressed one directly in a list counts.
        if kind == .text, parent == "AXList", pressable, attribute(element, "AXARIAPosInSet") != nil { kind = .cell }

        var settable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable)
        var selected = (attribute(element, kAXSelectedAttribute) as? NSNumber)?.boolValue
        if let current = attribute(element, "AXARIACurrent") as? String { selected = current != "false" }
        if selected == nil, kind == .radio || kind == .tab, let on = raw as? NSNumber { selected = on.boolValue }
        let level = kind == .heading
            ? ((raw as? NSNumber)?.intValue ?? (attribute(element, "AXHeadingLevel") as? NSNumber)?.intValue).flatMap { $0 > 0 ? $0 : nil }
            : nil

        var children: [A11yNode] = []
        // The title text of a window is named by the window itself.
        let title = kind == .window ? attribute(element, kAXTitleUIElementAttribute) : nil
        if depth < 80 {
            for child in elements(element, kAXChildrenAttribute) where budget > 0 {
                if let title, CFEqual(child, title) { continue }
                if isSystem(string(child, kAXRoleAttribute), string(child, kAXSubroleAttribute)) { continue }
                children.append(node(child, parent: axRole, depth: depth + 1, budget: &budget))
            }
        }
        // WebKit gives every element an AXIndex: only a row's says where it stands in a set.
        let positioned = attribute(element, "AXARIAPosInSet") != nil || (kind == .row && attribute(element, kAXIndexAttribute) != nil)
        return A11yNode(role: kind, label: label, value: value, settable: settable.boolValue, selected: selected,
                        positioned: positioned,
                        level: level, pressable: pressable,
                        frame: frame(element), children: children)
    }
}
