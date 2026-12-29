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
    try see("10,000 photos")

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
