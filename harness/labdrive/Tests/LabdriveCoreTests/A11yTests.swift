import Foundation
import Testing
@testable import LabdriveCore

private func box(_ x: Double, _ y: Double, _ w: Double = 100, _ h: Double = 40) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

private func result(_ item: String, _ verdicts: [A11yVerdict]) -> A11yResult { verdicts.first { $0.item == item }!.result }

private func judge(_ children: [A11yNode], screen: A11yScreen = .app, targets: [String: CGRect] = [:],
                   platform: A11yPlatform = .mac) -> [A11yVerdict] {
    let root = A11yNode(role: .window, label: "w", frame: box(0, 0, 1000, 800), children: children)
    return A11y.judge([A11yCapture(screen: screen, root: root, targets: targets)], platform)
}

@Test func theFixtureShapeFailsExactlyA1A6A11() {
    let verdicts = judge([
        A11yNode(role: .button, pressable: true, frame: box(100, 50, 80, 40)),
        A11yNode(role: .image, frame: box(100, 200, 400, 300)),
        A11yNode(role: .button, label: "Small", pressable: true, frame: box(100, 600, 20, 20)),
    ], targets: ["viewer.image": box(100, 200, 400, 300)])
    #expect(verdicts.filter { $0.result == .fail }.map(\.item) == ["A1", "A6", "A11"])
    #expect(verdicts.count == 12)
}

@Test func aNameMayComeFromTheTextInside() {
    let button = A11yNode(role: .button, pressable: true, frame: box(0, 0),
                          children: [A11yNode(role: .text, label: "Save", frame: box(0, 0))])
    #expect(result("A1", judge([button])) == .pass)
}

@Test func aPressableGroupDoesNotFitItsRole() {
    #expect(result("A2", judge([A11yNode(role: .group, label: "x", pressable: true, frame: box(0, 0))])) == .fail)
}

@Test func theNextColumnMayStartHigherButNotTheSameOne() {
    let two = [A11yNode(role: .text, label: "a", frame: box(0, 500)), A11yNode(role: .text, label: "b", frame: box(300, 0))]
    #expect(result("A12", judge(two)) == .pass)
    let back = [A11yNode(role: .text, label: "a", frame: box(0, 500)), A11yNode(role: .text, label: "b", frame: box(0, 0))]
    #expect(result("A12", judge(back)) == .fail)
}

@Test func navigationNeedsOneSelectedItemInAList() {
    func item(_ name: String, _ y: Double, _ selected: Bool?) -> A11yNode {
        A11yNode(role: .row, label: name, selected: selected, frame: box(0, y, 200, 30))
    }
    let targets = ["nav.photos": CGRect(x: 50, y: 15, width: 0, height: 0), "nav.board": CGRect(x: 50, y: 55, width: 0, height: 0)]
    func nav(_ a: Bool?, _ b: Bool?) -> A11yResult {
        let list = A11yNode(role: .outline, frame: box(0, 0, 200, 80), children: [item("Photos", 0, a), item("Board", 40, b)])
        return result("A3", judge([list], targets: targets))
    }
    #expect(nav(true, false) == .pass)
    #expect(nav(true, true) == .fail)
    #expect(nav(true, nil) == .fail)
}

@Test func theViewerMayCoverTheNavigation() {
    let targets = ["nav.photos": CGRect(x: 50, y: 15, width: 0, height: 0)]
    #expect(result("A3", judge([], screen: .viewer, targets: targets)) == .notApplicable)
}

@Test func aFullWalkNeedsEveryScreensTarget() {
    let placed = ["nav.photos", "nav.board", "nav.reader", "nav.theme", "photos.grid", "viewer.image", "board.card", "theme.scheme.dark"]
    #expect(A11y.missingTargets(placed) == ["photos.cell"])
    #expect(A11y.missingTargets([String]()).contains("theme.*"))
}

@Test func anArmWithoutEveryTargetIsNotRecorded() throws {
    let arm = try Arm(toml: """
        id = "x"
        platform = "macos"
        bundle_id = "x"
        app = "X.app"
        family = "single"
        """)
    #expect(arm.walkProblem?.contains("nav.photos") == true)
}

@Test func aThumbnailIsNotTheViewer() {
    let tile = A11yNode(role: .image, label: "A tree", frame: box(400, 300, 160, 120))
    #expect(result("A6", judge([tile], screen: .viewer, targets: ["viewer.image": box(100, 100, 800, 600)])) == .fail)
}

@Test func theSelectionMayBeOnTheRowAroundACell() {
    let cell = A11yNode(role: .cell, label: "Photos", selected: false, frame: box(0, 0, 200, 30))
    let row = A11yNode(role: .row, selected: true, frame: box(0, 0, 200, 30), children: [cell])
    let list = A11yNode(role: .outline, frame: box(0, 0, 200, 30), children: [row])
    #expect(result("A3", judge([list], targets: ["nav.photos": CGRect(x: 50, y: 15, width: 0, height: 0)])) == .pass)
}

@Test func aCardNeedsALabelledColumn() {
    let target = ["board.card": box(10, 10, 200, 60)]
    let card = A11yNode(role: .group, label: "Write tests", frame: box(10, 10, 200, 60))
    let column = A11yNode(role: .group, label: "Todo", frame: box(0, 0, 220, 700), children: [card])
    #expect(result("A7", judge([column], screen: .board, targets: target)) == .pass)
    #expect(result("A7", judge([card], screen: .board, targets: target)) == .fail)
}

@Test func headingsNeedALevelAndThePhoneCannotSeeThem() {
    let heading = A11yNode(role: .heading, label: "Intro", frame: box(0, 0))
    #expect(result("A8", judge([heading], screen: .reader)) == .fail)
    #expect(result("A8", judge([heading], screen: .reader, platform: .phone)) == .notApplicable)
    #expect(result("A8", judge([], screen: .reader)) == .fail)
}
