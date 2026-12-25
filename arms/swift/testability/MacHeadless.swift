// arm-check's testability commands of the Mac arm (spec/arm-toml.md), run by headless.sh in a test process of the app: the
// shell in a window that is never on a display, read through the accessibility API, photographed by AppKit and driven by
// synthesized events. Not part of the app and not counted by LOC.
import AppKit
import LabKit
import SwiftUI
import Testing

@testable import LabMac

@MainActor
struct Headless {
    @Test func run() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let verb = environment["LAB_VERB"] else { return }
        let output = URL(fileURLWithPath: try #require(environment["LAB_OUT"]))
        let home = FileManager.default.temporaryDirectory.appending(path: "lab-headless-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let model = AppModel(paths: LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path]))
        model.screen = .board
        try #require(model.failure == nil)

        let host = NSHostingView(rootView: Shell(model: model))
        let window = OffscreenWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: 1280, height: 800), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // SwiftUI builds its accessibility tree once an assistive client has announced itself: VoiceOver does it like this.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.contentView = host
        window.orderFrontRegardless()
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.makeKey()
        defer { window.close() }

        let first = try #require(model.board.ordered(model.board.columns[0].id).first)
        let tree = try await idle(host) { $0.mentions(first.title) }

        switch verb {
        case "tree":
            try tree.text().write(to: output, atomically: true, encoding: .utf8)
        case "a11y":
            try JSONSerialization.data(withJSONObject: tree.json(), options: [.prettyPrinted]).write(to: output)
        case "screenshot":
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: output)
        case "input":
            // Rename the first card as a user does: double click, select all, type, Return.
            let card = tree.first(where: { $0.role == "AXButton" && $0.label.contains(first.title) })
            let frame = try #require(card).frame
            let point = window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY))
            try click(window, at: point, count: 1)
            try click(window, at: point, count: 2)
            let editor = try await wait("title field") { window.firstResponder as? NSTextView }
            editor.selectAll(nil)
            editor.insertText("Renamed by script", replacementRange: editor.selectedRange())
            try key(window, "\r", code: 36)
            _ = try await idle(host) { _ in model.board.card(first.id)?.title == "Renamed by script" }
            try "renamed card \(first.id)\n".write(to: output, atomically: true, encoding: .utf8)
        default:
            Issue.record("unknown verb \(verb)")
        }
    }

    private func click(_ window: NSWindow, at point: NSPoint, count: Int) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count,
                    pressure: type == .leftMouseDown ? 1 : 0))
            window.sendEvent(event)
        }
    }

    private func key(_ window: NSWindow, _ characters: String, code: UInt16) throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = try #require(
                NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters,
                    charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
            window.sendEvent(event)
        }
    }

    private func wait<T>(_ what: String, _ probe: () -> T?) async throws -> T {
        let end = ContinuousClock.now + .seconds(15)
        while ContinuousClock.now < end {
            if let found = probe() { return found }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw Missing(what: what)
    }

    /// Idle: `until` holds and the tree is unchanged for half a second.
    private func idle(_ root: NSView, until: (Node) -> Bool) async throws -> Node {
        var last = ""
        var since = ContinuousClock.now
        return try await wait("idle tree") { () -> Node? in
            root.layoutSubtreeIfNeeded()
            let tree = Node(root)
            let now = tree.text()
            if now != last {
                last = now
                since = .now
                return nil
            }
            return .now - since >= .milliseconds(500) && until(tree) ? tree : nil
        }
    }

    struct Missing: Error { let what: String }
}

/// AppKit moves a titled window back onto a display; this one stays where no display is.
private final class OffscreenWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var isKeyWindow: Bool { true }
}

/// One element of the accessibility tree.
struct Node {
    var role = ""
    var label = ""
    var value = ""
    var identifier = ""
    var frame = NSRect.zero
    var children: [Node] = []

    init(_ element: Any) {
        guard let element = element as? NSObject else { return }
        func read(_ key: String) -> Any? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
        }
        role = read("accessibilityRole") as? String ?? ""
        label = read("accessibilityLabel") as? String ?? read("accessibilityTitle") as? String ?? ""
        value = read("accessibilityValue").map { "\($0)" } ?? ""
        identifier = read("accessibilityIdentifier") as? String ?? ""
        frame = (read("accessibilityFrame") as? NSValue)?.rectValue ?? .zero
        children = (read("accessibilityChildren") as? [Any] ?? []).map(Node.init)
    }

    func first(where matches: (Node) -> Bool) -> Node? {
        if matches(self) { return self }
        for child in children {
            if let found = child.first(where: matches) { return found }
        }
        return nil
    }

    func mentions(_ text: String) -> Bool {
        first(where: { $0.label.contains(text) || $0.value.contains(text) }) != nil
    }

    func text(depth: Int = 0) -> String {
        var line = String(repeating: "  ", count: depth) + role
        if !identifier.isEmpty { line += " [\(identifier)]" }
        if !label.isEmpty { line += " \"\(label)\"" }
        if !value.isEmpty { line += " = \(value)" }
        return ([line] + children.map { $0.text(depth: depth + 1) }).joined(separator: "\n")
    }

    func json() -> [String: Any] {
        [
            "role": role, "label": label, "value": value, "identifier": identifier,
            "frame": [frame.minX, frame.minY, frame.width, frame.height], "children": children.map { $0.json() },
        ]
    }
}
