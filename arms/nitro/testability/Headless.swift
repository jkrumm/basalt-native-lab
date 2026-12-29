// arm-check's testability commands of the NitroUI arm, run by headless.sh against the built app on the simulator. Not part
// of the app and not counted by LOC. A test finds a view by its accessibility label: NitroUI 0.8.0 has no test id.
import XCTest

final class Headless: XCTestCase {
  private let app = XCUIApplication(bundleIdentifier: "com.jkrumm.basaltlab.nitro.ios")

  func testVerb() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let verb = environment["LAB_VERB"] else { return }
    let output = URL(fileURLWithPath: try XCTUnwrap(environment["LAB_OUT"]))
    let shots = environment["LAB_SHOTS"].map { URL(fileURLWithPath: $0) }
    app.launchArguments = ["--lab-reset", "--lab-goto", "photos"]
    app.launchEnvironment["LAB_DATASET_DIR"] = environment["LAB_DATASET_DIR"]
    app.launch()
    // The grid's images carry no label (NitroUI has none), so the Select button stands for the screen.
    XCTAssertTrue(app.buttons["Select"].firstMatch.waitForExistence(timeout: 15), "no Select")

    switch verb {
    case "tree":
      try app.debugDescription.write(to: output, atomically: true, encoding: .utf8)
    case "a11y":
      try JSONSerialization.data(withJSONObject: json(app.snapshot()), options: [.prettyPrinted]).write(to: output)
    case "input":
      var log: [String] = []
      func step(_ name: String) throws {
        log.append(name)
        if let shots {
          try app.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("\(log.count)-\(name).png"))
        }
      }
      try step("photos")
      try photos(step)
      app.tabBars.buttons["Board"].tap()
      try see("800 cards")
      try step("board")
      app.staticTexts["Details"].firstMatch.tap()
      try see("Details of board")
      try step("sheet")
      let bar = app.navigationBars["Details"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
      bar.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
      XCTAssertTrue(app.staticTexts["Details of board"].waitForNonExistence(timeout: 5))
      app.buttons["Toggle Color Scheme"].firstMatch.tap()
      Thread.sleep(forTimeInterval: 1)
      try step("dark")
      let field = app.searchFields.firstMatch
      field.tap()
      field.typeText("ab")
      try see("Search: ab")
      try step("search")
      try (log.joined(separator: "\n") + "\n").write(to: output, atomically: true, encoding: .utf8)
    default:
      XCTFail("unknown verb \(verb)")
    }
  }

  /// P1 to P6 on the grid's first cells. A thumbnail has no label, so cells and pages are tapped by place.
  private func photos(_ step: (String) throws -> Void) throws {
    func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    func pause() { Thread.sleep(forTimeInterval: 1) }
    func title() -> String { app.navigationBars.firstMatch.identifier }

    pause()
    at(0.5, 0.55).press(forDuration: 0.05, thenDragTo: at(0.5, 0.25))
    pause()
    try step("scrolled")
    app.buttons["Select"].firstMatch.tap()
    at(0.12, 0.45).tap()
    at(0.37, 0.45).tap()
    pause()
    try step("selected")
    app.buttons["Done"].firstMatch.tap()

    at(0.12, 0.45).tap()
    let info = app.buttons["Photo Info"].firstMatch
    XCTAssertTrue(info.waitForExistence(timeout: 5), "no viewer")
    pause()
    try step("viewer")
    let first = title()
    at(0.5, 0.45).doubleTap()
    pause()
    try step("zoomed")
    at(0.5, 0.45).doubleTap()
    pause()
    // On the page itself: a pinch on the window puts a finger on the tab bar.
    let page = app.images.matching(identifier: "Photo").allElementsBoundByIndex.first { $0.isHittable }
    try XCTUnwrap(page, "no photo page").pinch(withScale: 0.6, velocity: -1)
    pause()
    try step("pinched")
    at(0.5, 0.45).doubleTap()
    pause()
    at(0.85, 0.45).press(forDuration: 0.05, thenDragTo: at(0.1, 0.45))
    pause()
    try step("swiped")
    XCTAssertNotEqual(title(), first, "the swipe turned no page")
    let second = title()
    at(0.9, 0.86).press(forDuration: 0.05, thenDragTo: at(0.1, 0.86))
    pause()
    try step("scrubbed")
    XCTAssertNotEqual(title(), second, "the filmstrip scrubbed nothing")
    info.tap()
    try see("Author")
    pause()
    try step("info")
    let bar = app.navigationBars["Photo Info"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
    bar.press(forDuration: 0.1, thenDragTo: at(0.5, 0.99))
    XCTAssertTrue(app.staticTexts["Author"].waitForNonExistence(timeout: 5))
    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(app.buttons["Select"].firstMatch.waitForExistence(timeout: 5), "no way back")
  }

  private func see(_ label: String) throws {
    XCTAssertTrue(app.staticTexts[label].firstMatch.waitForExistence(timeout: 15), "no \(label)")
  }

  private func json(_ node: XCUIElementSnapshot) -> [String: Any] {
    [
      "type": node.elementType.rawValue,
      "label": node.label,
      "value": node.value.map { "\($0)" } ?? "",
      "frame": [node.frame.minX, node.frame.minY, node.frame.width, node.frame.height],
      "children": node.children.map { json($0) },
    ]
  }
}
