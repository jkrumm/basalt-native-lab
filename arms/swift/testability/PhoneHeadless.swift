// arm-check's testability commands of the iPhone arm (spec/arm-toml.md), run by headless.sh in a test process of the app on
// the pinned simulator, no GUI session: the shell in a window of its own, read and driven through the accessibility API.
// The screenshot is scripts/sim-shot.sh. Not part of the app and not counted by LOC.
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import LabPhone

@MainActor
struct Headless {
    @Test func run() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let verb = environment["LAB_VERB"] else { return }
        let output = URL(fileURLWithPath: try #require(environment["LAB_OUT"]))
        try enableAccessibility()
        let model = PhoneModel()
        model.screen = .board
        try #require(model.failure == nil)

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Shell(model: model))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let first = try #require(model.board.ordered(model.board.columns[0].id).first)
        let tree = try await idle(window) { $0.first(where: { $0.label.contains(first.title) }) != nil }

        switch verb {
        case "tree":
            try tree.text().write(to: output, atomically: true, encoding: .utf8)
        case "a11y":
            try JSONSerialization.data(withJSONObject: tree.json(), options: [.prettyPrinted]).write(to: output)
        case "input":
            // Set the first card's estimate as VoiceOver does: activate the card (its badge's action), type, Return. A tap
            // on the card is a gesture, which no public API synthesizes, so the rename of the Mac arm is out of reach.
            let estimate = (first.estimate ?? 0) % 13 + 1
            let card = try #require(tree.first(where: { $0.button && $0.label.contains(first.title) }))
            #expect(card.element?.accessibilityActivate() == true)
            let field = try await wait("estimate field") { Self.editor(in: window) }
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
            field.insertText(String(estimate))
            _ = field.delegate?.textFieldShouldReturn?(field)
            field.resignFirstResponder()
            _ = try await idle(window) { _ in model.board.card(first.id)?.estimate == estimate }
            #expect(model.board.editing == nil)
            try "card \(first.id) estimate \(estimate)\n".write(to: output, atomically: true, encoding: .utf8)
        default:
            Issue.record("unknown verb \(verb)")
        }
    }

    /// UIKit and SwiftUI build the accessibility tree only for an assistive client. A test process announces one through
    /// the same private switch XCUITest flips.
    private func enableAccessibility() throws {
        let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
        let symbol = try #require(dlsym(library, "_AXSSetAutomationEnabled"))
        unsafeBitCast(symbol, to: (@convention(c) (Int32) -> Void).self)(1)
    }

    private static func editor(in view: UIView) -> UITextField? {
        if let field = view as? UITextField, field.isFirstResponder { return field }
        return view.subviews.lazy.compactMap { editor(in: $0) }.first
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
    private func idle(_ root: UIView, until: (Node) -> Bool) async throws -> Node {
        var last = ""
        var since = ContinuousClock.now
        return try await wait("idle tree") { () -> Node? in
            root.layoutIfNeeded()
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

/// One element of the accessibility tree; a view that is no element stands for its subviews.
struct Node {
    var type = ""
    var label = ""
    var value = ""
    var identifier = ""
    var button = false
    var frame = CGRect.zero
    var children: [Node] = []
    weak var element: NSObject?

    init(_ object: NSObject) {
        element = object
        type = String(describing: Swift.type(of: object))
        label = object.accessibilityLabel ?? ""
        value = object.accessibilityValue ?? ""
        identifier = (object as? UIAccessibilityIdentification)?.accessibilityIdentifier ?? ""
        button = object.accessibilityTraits.contains(.button)
        frame = object.accessibilityFrame
        if object.isAccessibilityElement { return }
        var inner = object.accessibilityElements?.compactMap { $0 as? NSObject } ?? []
        if inner.isEmpty {
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                inner = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
            }
        }
        if inner.isEmpty, let view = object as? UIView { inner = view.subviews.filter { !$0.isHidden } }
        children = inner.map(Node.init)
    }

    func first(where matches: (Node) -> Bool) -> Node? {
        if matches(self) { return self }
        for child in children {
            if let found = child.first(where: matches) { return found }
        }
        return nil
    }

    func text(depth: Int = 0) -> String {
        var line = String(repeating: "  ", count: depth) + type
        if !identifier.isEmpty { line += " [\(identifier)]" }
        if !label.isEmpty { line += " \"\(label)\"" }
        if !value.isEmpty { line += " = \(value)" }
        return ([line] + children.map { $0.text(depth: depth + 1) }).joined(separator: "\n")
    }

    func json() -> [String: Any] {
        [
            "type": type, "label": label, "value": value, "identifier": identifier, "button": button,
            "frame": [frame.minX, frame.minY, frame.width, frame.height], "children": children.map { $0.json() },
        ]
    }
}
