import XCTest

// The phone side of `labdrive a11y`: the same judge (LabdriveCore/A11y.swift, compiled into this bundle) over the XCUITest
// snapshot. Input, from the environment like LabScenarioTests:
//   LAB_BUNDLE_ID      the arm's bundle id (or any installed app's)
//   LAB_A11Y_TARGETS   optional JSON {"nav.photos": [x, y], "photos.grid": [x, y, w, h]}, window fractions. Without it the
//                      app is walked as it opens (no --lab-goto).

final class LabA11yTests: XCTestCase {
    func testA11y() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        let bundle = try XCTUnwrap(env["LAB_BUNDLE_ID"], "LAB_BUNDLE_ID is not set")
        let text = env["LAB_A11Y_TARGETS"] ?? ""
        let fractions = text.isEmpty ? [:] : try JSONDecoder().decode([String: [Double]].self, from: Data(text.utf8))
        let screens: [A11yScreen] = fractions.isEmpty ? [.app] : [.photos, .viewer, .board, .reader, .theme]

        var captures: [A11yCapture] = []
        for screen in screens where screen != .viewer || fractions["photos.cell"] != nil {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchArguments = screen == .app ? [] : ["--lab-goto", screen == .viewer ? "photos" : screen.rawValue]
            app.launch()
            var root = try settled(app)
            let window = app.frame
            let targets = fractions.mapValues { v in
                CGRect(x: window.minX + window.width * v[0], y: window.minY + window.height * v[1],
                       width: v.count > 2 ? window.width * v[2] : 0, height: v.count > 3 ? window.height * v[3] : 0)
            }
            if screen == .viewer, let cell = fractions["photos.cell"] {
                app.coordinate(withNormalizedOffset: CGVector(dx: cell[0], dy: cell[1])).doubleTap()
                root = try settled(app)
            }
            captures.append(A11yCapture(screen: screen, root: root, targets: targets))
            app.terminate()
        }

        let verdicts = A11y.judge(captures, .phone)
        let attachment = XCTAttachment(uniformTypeIdentifier: "public.json", name: "a11y.json", payload: try JSONEncoder().encode(verdicts))
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The tree once two snapshots half a second apart agree on its size.
    private func settled(_ app: XCUIApplication) throws -> A11yNode {
        let deadline = Date().addingTimeInterval(30)
        var last = 0
        Thread.sleep(forTimeInterval: 1.5)
        while Date() < deadline {
            let root = node(try app.snapshot(), parent: nil)
            let count = size(root)
            if count > 1, count == last { return root }
            last = count
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("the app showed no steady screen in 30 s")
        return A11yNode(role: .window)
    }

    private func size(_ node: A11yNode) -> Int { node.children.reduce(1) { $0 + size($1) } }

    private func role(_ type: XCUIElement.ElementType, parent: XCUIElement.ElementType?) -> A11yRole {
        switch type {
        case .button: return parent == .tabBar ? .tab : parent == .segmentedControl ? .radio : .button
        case .link: return .link
        case .checkBox: return .checkbox
        case .radioButton: return .radio
        case .popUpButton, .menuButton, .picker, .pickerWheel: return .popup
        case .slider, .stepper: return .slider
        case .textField, .secureTextField, .searchField, .textView: return .textField
        case .switch, .toggle: return .toggle
        case .image: return .image
        case .staticText: return .text
        case .tableRow: return .row
        case .cell: return .cell
        case .menuItem: return .menuItem
        case .table, .collectionView: return .list
        case .tabBar: return .tabBar
        case .radioGroup, .segmentedControl: return .radioGroup
        case .outline: return .outline
        case .window, .application: return .window
        case .webView: return .webArea
        case .scrollView: return .scrollArea
        case .other, .group, .toolbar, .navigationBar, .layoutArea: return .group
        default: return .other
        }
    }

    private func node(_ snapshot: XCUIElementSnapshot, parent: XCUIElement.ElementType?) -> A11yNode {
        let kind = role(snapshot.elementType, parent: parent)
        var label = snapshot.label
        if label.isEmpty, kind == .textField { label = snapshot.placeholderValue ?? "" }
        let value = snapshot.value.map { "\($0)" }
        // The snapshot has no heading trait, no position and no press action of its own: a tab bar gives the position, and an
        // element is pressable when its type is. An empty field has no value and still takes one.
        return A11yNode(role: kind, label: label, value: value ?? (kind == .textField ? "" : nil),
                        settable: kind == .textField && snapshot.isEnabled,
                        selected: kind == .tab || kind == .radio || snapshot.isSelected ? snapshot.isSelected : nil,
                        pressable: kind.pressable, frame: snapshot.frame,
                        children: snapshot.children.map { node($0, parent: snapshot.elementType) })
    }
}

private extension A11yRole {
    var pressable: Bool { [.button, .link, .checkbox, .radio, .popup, .toggle, .tab].contains(self) }
}
