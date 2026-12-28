import CoreGraphics
import Foundation

// The automatic half of spec/a11y.md. Pure: both walkers (the Mac's AX tree, the phone's XCUITest snapshot) build the same
// nodes and this judges them. The ios-runner compiles this file too, so it imports only what both platforms have.

public enum A11yRole: String, Codable, Sendable {
    case window, button, link, checkbox, radio, popup, slider, textField, toggle, tab, image, heading, text
    case row, cell, menuItem, list, tabBar, radioGroup, outline, group, webArea, scrollArea, other

    var actionable: Bool { [.button, .link, .checkbox, .radio, .popup, .slider, .textField, .toggle, .tab].contains(self) }
    /// Roles that may be pressed: the actionable ones and the containers of a selectable item.
    var pressFits: Bool { actionable || [.row, .cell, .menuItem].contains(self) }
    /// Frames of the window, a document and a scroller say nothing about a name or a column.
    var structural: Bool { [.window, .webArea, .scrollArea].contains(self) }
}

public struct A11yNode: Codable, Sendable {
    public var role: A11yRole
    public var label: String
    public var value: String?
    public var settable: Bool
    /// Nil when the element exposes no selected state at all.
    public var selected: Bool?
    /// The element exposes its own position in a set.
    public var positioned: Bool
    public var level: Int?
    public var pressable: Bool
    /// Screen points, origin top left.
    public var frame: CGRect
    public var children: [A11yNode]

    public init(role: A11yRole, label: String = "", value: String? = nil, settable: Bool = false, selected: Bool? = nil,
                positioned: Bool = false, level: Int? = nil, pressable: Bool = false, frame: CGRect = .zero, children: [A11yNode] = []) {
        self.role = role
        self.label = label
        self.value = value
        self.settable = settable
        self.selected = selected
        self.positioned = positioned
        self.level = level
        self.pressable = pressable
        self.frame = frame
        self.children = children
    }

    /// Its own label, else the text inside it.
    var name: String {
        if !label.isEmpty { return label }
        return children.map(\.name).filter { !$0.isEmpty }.joined(separator: " ")
    }
}

public enum A11yScreen: String, Codable, Sendable, CaseIterable {
    /// Any tree without an arm's screens: a fixture, a system app.
    case app
    case photos, viewer, board, reader, theme
}

/// One screen's tree with the arm's targets as screen rectangles (a point target is an empty rectangle).
public struct A11yCapture: Sendable {
    public var screen: A11yScreen
    public var root: A11yNode
    public var targets: [String: CGRect]

    public init(screen: A11yScreen, root: A11yNode, targets: [String: CGRect]) {
        self.screen = screen
        self.root = root
        self.targets = targets
    }
}

public enum A11yResult: String, Codable, Sendable {
    case pass, fail
    case notApplicable = "n/a"
}

public struct A11yVerdict: Codable, Sendable, Equatable {
    public var item: String
    public var result: A11yResult
    public var details: [String]
}

public struct A11yPlatform: Sendable {
    public var minHit: Double
    /// Whether the walker can see a heading at all (A8).
    public var headings: Bool

    public static let mac = A11yPlatform(minHit: 24, headings: true)
    public static let phone = A11yPlatform(minHit: 44, headings: false)
}

public enum A11y {
    public static let items = (1...12).map { "A\($0)" }

    /// The targets a full walk needs that an arm does not place: without one, a screen or an item is silently skipped.
    public static func missingTargets(_ placed: some Collection<String>) -> [String] {
        let needed = ["nav.photos", "nav.board", "nav.reader", "nav.theme", "photos.grid", "photos.cell", "viewer.image", "board.card"]
        return needed.filter { !placed.contains($0) } + (placed.contains { $0.hasPrefix("theme.") } ? [] : ["theme.*"])
    }

    public static func judge(_ captures: [A11yCapture], _ platform: A11yPlatform) -> [A11yVerdict] {
        var passed: Set<String> = [], failures: [String: [String]] = [:]
        for capture in captures {
            var screen = Judge(capture: capture, platform: platform)
            screen.run()
            passed.formUnion(screen.passed)
            for (item, details) in screen.failures {
                failures[item, default: []] += details.map { "\(capture.screen.rawValue): \($0)" }
            }
        }
        return items.map { item in
            if let details = failures[item] { return A11yVerdict(item: item, result: .fail, details: details) }
            return A11yVerdict(item: item, result: passed.contains(item) ? .pass : .notApplicable, details: [])
        }
    }
}

private func describe(_ node: A11yNode) -> String {
    let f = node.frame
    let name = node.name.isEmpty ? "" : " \"\(node.name.prefix(40))\""
    return "\(node.role.rawValue)\(name) at \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))"
}

private func shown(_ node: A11yNode) -> Bool { node.frame.width > 0 && node.frame.height > 0 }

/// A side of at most this many points is a sliver: a focus guard, a visually hidden text, what a scroller clipped away.
private let sliver: CGFloat = 2

/// The press belongs to what it holds: a delegated handler on a web container, not a control of its own.
private func holdsControls(_ node: A11yNode) -> Bool {
    node.children.contains { $0.pressable || $0.role.actionable || holdsControls($0) }
}

/// A split view's divider that a stack reports as a slider: the other stacks report theirs as no control at all.
private func divider(_ node: A11yNode, in window: CGRect) -> Bool {
    node.role == .slider && node.name.isEmpty && node.frame.width <= 8 && node.frame.height >= window.height / 2
}

/// Whether a reader finds anything in it: an empty container has no place in the reading order.
private func readable(_ node: A11yNode) -> Bool {
    ![.group, .list, .other].contains(node.role) || !(node.value ?? "").isEmpty || node.children.contains(where: readable)
}

private struct Judge {
    let capture: A11yCapture
    let platform: A11yPlatform
    var passed: Set<String> = []
    var failures: [String: [String]] = [:]

    /// A node with its ancestors, nearest last.
    typealias Found = (node: A11yNode, up: [A11yNode])

    private var all: [Found] = []

    init(capture: A11yCapture, platform: A11yPlatform) {
        self.capture = capture
        self.platform = platform
        func walk(_ node: A11yNode, _ up: [A11yNode]) {
            all.append((node, up))
            for child in node.children { walk(child, up + [node]) }
        }
        walk(capture.root, [])
    }

    /// In the window and more than a sliver of it. The same question for a DOM, which keeps what a scroller hides in the
    /// tree, and for native lazy views, which do not.
    private func visible(_ node: A11yNode) -> Bool {
        let seen = node.frame.intersection(capture.root.frame)
        return !seen.isNull && seen.width > sliver && seen.height > sliver
    }

    /// Low only because a scroller cuts it off: it ends on the edge of a tall container that holds it (not the window, not a wrapper
    /// that hugs it), and the same control (role and width) is full height elsewhere. Chromium exposes no scroll area to ask.
    private func cut(_ node: A11yNode, _ up: [A11yNode]) -> Bool {
        guard node.frame.height < platform.minHit, node.frame.width >= platform.minHit,
              up.contains(where: { $0.role != .window && $0.frame.height >= 200 && abs($0.frame.maxY - node.frame.maxY) <= 1 }) else { return false }
        return all.contains { other, _ in
            other.role == node.role && abs(other.frame.width - node.frame.width) <= 1 && other.frame.height >= platform.minHit
        }
    }

    private mutating func check(_ item: String, _ ok: Bool, _ detail: @autoclosure () -> String) {
        if ok { passed.insert(item) } else { failures[item, default: []].append(detail()) }
    }

    mutating func run() {
        everyScreen()
        order(capture.root)
        let screen = capture.screen
        func on(_ wanted: A11yScreen) -> Bool { screen == wanted || screen == .app }
        // The viewer may cover the sidebar or tab bar.
        if screen != .viewer { navigation() }
        if on(.photos) { thumbnails() }
        if on(.viewer) { viewerImage() }
        if on(.board) { card() }
        if on(.reader) { headings() }
        if screen == .reader { chart() }
        if on(.theme) { themeControls() }
    }

    /// A1, A2, A4, A11.
    private mutating func everyScreen() {
        let minHit = platform.minHit
        for (node, up) in all where visible(node) && !divider(node, in: capture.root.frame) {
            if node.role.actionable {
                check("A1", !node.name.isEmpty, "no name: \(describe(node))")
                let inText = node.role == .link && (up.last.map { $0.role == .text || $0.children.contains { $0.role == .text } } ?? false)
                if !inText && !cut(node, up) {
                    check("A11", node.frame.width >= minHit && node.frame.height >= minHit,
                          "smaller than \(Int(minHit)) pt: \(describe(node))")
                }
            }
            let ownPress = node.pressable && !node.role.structural && !up.contains { $0.role.actionable }
                && !(!node.role.pressFits && holdsControls(node))
                // An unnamed container with nothing in it is a backdrop, which no screen reader stops at.
                && !(node.name.isEmpty && !readable(node))
            if node.role.actionable || ownPress {
                check("A2", !node.pressable || node.role.pressFits, "pressable with the role \(describe(node))")
            }
            if node.role == .textField {
                check("A4", node.value != nil && node.settable, "no settable value: \(describe(node))")
            }
        }
    }

    /// A12, within each set of siblings: a next column may start higher, but only to the right.
    private mutating func order(_ node: A11yNode) {
        let read = node.children.filter { visible($0) && readable($0) }
        for (a, b) in zip(read, read.dropFirst()) {
            let above = b.frame.maxY <= a.frame.minY && b.frame.minX < a.frame.maxX
            // Lines of running text overlap by a fraction: a row shares more than half the lower of the two heights.
            let overlap = min(a.frame.maxY, b.frame.maxY) - max(a.frame.minY, b.frame.minY)
            let sameRow = overlap > min(a.frame.height, b.frame.height) / 2
            check("A12", !above && !(sameRow && b.frame.maxX <= a.frame.minX), "\(describe(b)) comes after \(describe(a))")
        }
        for child in node.children { order(child) }
    }

    private func centre(_ name: String) -> CGPoint? {
        capture.targets[name].map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    /// The deepest node under a point that satisfies the predicate.
    private func node(at point: CGPoint, where wanted: (A11yNode) -> Bool) -> Found? {
        all.filter { shown($0.node) && $0.node.frame.contains(point) && wanted($0.node) }.max { $0.up.count < $1.up.count }
    }

    /// A3.
    private mutating func navigation() {
        let names = ["nav.photos", "nav.board", "nav.reader", "nav.theme"].filter { capture.targets[$0] != nil }
        guard !names.isEmpty else { return }
        var selected = 0
        for name in names {
            guard let at = centre(name), let found = node(at: at, where: { $0.role.pressFits }) else {
                check("A3", false, "no item at \(name)")
                continue
            }
            let parents = found.up.suffix(2).map(\.role)
            let positioned = found.node.positioned || parents.contains { [.list, .tabBar, .radioGroup, .outline].contains($0) }
            // An outline exposes the selection on the row, not on the cell inside it.
            let states = ([found.node] + found.up.suffix(2).filter { $0.role.pressFits }).compactMap(\.selected)
            check("A3", !states.isEmpty && positioned,
                  "\(name) exposes \(states.isEmpty ? "no selected state" : "no position"): \(describe(found.node))")
            if states.contains(true) { selected += 1 }
        }
        if failures["A3"] == nil { check("A3", selected == 1, "\(selected) navigation items are selected") }
    }

    /// A5: the outermost tiles inside the grid.
    private mutating func thumbnails() {
        guard let grid = capture.targets["photos.grid"] else { return }
        func tile(_ n: A11yNode) -> Bool {
            [.image, .button, .cell, .checkbox, .radio, .link].contains(n.role) && n.frame.width >= 40 && n.frame.height >= 40
                && n.frame.width <= grid.width * 0.6 && grid.contains(CGPoint(x: n.frame.midX, y: n.frame.midY))
        }
        let tiles = all.filter { tile($0.node) && !$0.up.contains(where: tile) }
        check("A5", !tiles.isEmpty, "no thumbnail is exposed in photos.grid")
        for found in tiles { check("A5", !found.node.name.isEmpty, "no label: \(describe(found.node))") }
    }

    /// A6.
    private mutating func viewerImage() {
        guard let place = capture.targets["viewer.image"] else { return }
        let images = all.filter { $0.node.role == .image && shown($0.node) && $0.node.frame.intersects(place) }
        guard let largest = images.max(by: { $0.node.frame.width * $0.node.frame.height < $1.node.frame.width * $1.node.frame.height }) else {
            check("A6", false, "no image at viewer.image")
            return
        }
        // A fitted photo fills one side of the viewer; a grid tile left over from a viewer that did not open fills neither.
        let seen = largest.node.frame.intersection(place)
        guard seen.width >= place.width * 0.6 || seen.height >= place.height * 0.6 else {
            check("A6", false, "the viewer is not open, the largest image at viewer.image is \(describe(largest.node))")
            return
        }
        check("A6", !largest.node.label.isEmpty, "no description: \(describe(largest.node))")
    }

    /// A7: the card is the outermost node that fills the target.
    private mutating func card() {
        guard let place = capture.targets["board.card"] else { return }
        let loose = place.insetBy(dx: -8, dy: -8), at = CGPoint(x: place.midX, y: place.midY)
        func inside(_ n: A11yNode) -> Bool { !n.role.structural && shown(n) && n.frame.contains(at) && loose.contains(n.frame) }
        guard let card = all.first(where: { inside($0.node) }) else {
            check("A7", false, "no element at board.card")
            return
        }
        let column = card.up.contains { !$0.role.structural && !$0.label.isEmpty }
        check("A7", !card.node.name.isEmpty && column,
              "\(card.node.name.isEmpty ? "no title" : "no labelled column above") : \(describe(card.node))")
    }

    /// A8.
    private mutating func headings() {
        guard platform.headings else { return }
        let found = all.filter { $0.node.role == .heading }
        if found.isEmpty {
            if capture.screen == .reader { check("A8", false, "no element has the heading role") }
            return
        }
        for heading in found { check("A8", heading.node.level != nil, "no level: \(describe(heading.node))") }
    }

    /// A9.
    private mutating func chart() {
        func named(_ n: A11yNode) -> Bool { n.label.localizedCaseInsensitiveContains("chart") }
        let charts = all.filter { $0.node.role != .text && named($0.node) && !$0.up.contains(where: named) }
        check("A9", charts.count == 1, "\(charts.count) elements are labelled as a chart")
    }

    /// A10.
    private mutating func themeControls() {
        for name in capture.targets.keys.filter({ $0.hasPrefix("theme.") }).sorted() {
            guard let at = centre(name), let found = node(at: at, where: { $0.role.actionable }) else {
                check("A10", false, "no control at \(name)")
                continue
            }
            check("A10", found.node.value != nil || found.node.selected != nil, "\(name) exposes no value: \(describe(found.node))")
        }
    }
}
