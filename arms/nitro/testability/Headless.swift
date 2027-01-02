// arm-check's testability commands of the NitroUI arm, run by headless.sh against the built app on the simulator. Not part
// of the app and not counted by LOC. A test finds a view by its accessibility label: NitroUI 0.8.0 has no test id.
import XCTest

final class Headless: XCTestCase {
  private let app = XCUIApplication(bundleIdentifier: "com.jkrumm.basaltlab.nitro.ios")

  func testVerb() throws {
    // A check that failed would otherwise be followed by steps on the wrong screen.
    continueAfterFailure = false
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
      try see("Backlog")
      try step("board")
      try board(step)
      try reader(step)
      try theme(step)
      try text(step)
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

  /// B2 to B7 on the Board: every change is read back from the screen, and the edit and the move after a relaunch.
  private func board(_ step: (String) throws -> Void) throws {
    // Move to, from the system's context menu; undo and redo.
    let moved = try firstCard()
    try menu(on: moved, tap: ["Move to", "Todo"]) { try step("menu") }
    try first(isNot: moved)
    app.buttons["Undo"].tap()
    try first(is: moved)
    app.buttons["Redo"].tap()
    try first(isNot: moved)

    // Drag from the first column onto the second.
    let dragged = try firstCard()
    let target = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55))
    app.staticTexts[dragged].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .press(forDuration: 0.8, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.3)
    try first(isNot: dragged)
    try step("dragged")

    // Inline edit: a tap selects, a second one edits, Return commits.
    let original = try firstCard()
    app.staticTexts[original].firstMatch.tap()
    app.staticTexts[original].firstMatch.tap()
    let field = app.textFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5), "no title field")
    field.typeText(" qzx\n")
    let edited = original + " qzx"
    try see(edited)

    // Both survive a relaunch, so the core holds them.
    app.terminate()
    app.launchArguments = ["--lab-goto", "board"]
    app.launch()
    try see("Backlog")
    try first(is: edited)

    // The search sheet finds the moved card and brings it on screen.
    app.buttons["Search Cards"].tap()
    let search = app.textFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 5), "no search field")
    Thread.sleep(forTimeInterval: 1)
    search.typeText(moved)
    try see(moved)
    try step("search-sheet")
    search.typeText("\n")
    XCTAssertTrue(search.waitForNonExistence(timeout: 5), "the sheet stayed")
    try see(moved)
    try step("found")

    // The chips and a swipe page the columns, two at a time.
    app.staticTexts["Done"].firstMatch.tap()
    try onScreen("Backlog", false)
    try step("page2")
    app.swipeRight()
    try onScreen("Backlog", true)

    // Cmd-K opens the sheet too.
    app.typeKey("k", modifierFlags: .command)
    XCTAssertTrue(search.waitForExistence(timeout: 5), "Cmd-K opened no sheet")
    Thread.sleep(forTimeInterval: 1)
    search.typeText("\n")
    XCTAssertTrue(search.waitForNonExistence(timeout: 5), "the sheet stayed")
    app.buttons["Toggle Color Scheme"].firstMatch.tap()
    Thread.sleep(forTimeInterval: 1)
    try step("board-dark")
    app.buttons["Toggle Color Scheme"].firstMatch.tap()
    app.staticTexts["Backlog"].firstMatch.tap()

    // Duplicate and Delete.
    let copied = try firstCard()
    try menu(on: copied, tap: ["Duplicate"])
    try firstColumn(holds: copied, times: 2)
    try menu(on: copied, tap: ["Delete"])
    try firstColumn(holds: copied, times: 1)
  }

  /// A card's context menu: a long press, then each item in turn. iOS 27 never calls an app with a context menu up idle, so
  /// XCUITest would sit out 60 s before and after every one of these events. They run without that wait and pause instead:
  /// a tap while the menu still opens or closes is lost.
  private func menu(on card: String, tap items: [String], opened: () throws -> Void = {}) throws {
    try withoutIdleWait {
      app.staticTexts[card].firstMatch.press(forDuration: 1)
      for (index, item) in items.enumerated() {
        XCTAssertTrue(app.buttons[item].waitForExistence(timeout: 10), "no \(item) in the context menu")
        Thread.sleep(forTimeInterval: 1)
        if index == 0 { try opened() }
        app.buttons[item].tap()
      }
      Thread.sleep(forTimeInterval: 2)
    }
  }

  /// XCUITest has no public switch for its idle wait. A renamed method fails here rather than bringing the 60 s back.
  private func withoutIdleWait(_ events: () throws -> Void) throws {
    let method = try XCTUnwrap(
      NSClassFromString("XCUIApplicationProcess").flatMap {
        class_getInstanceMethod($0, NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:"))
      }, "XCUITest has no idle wait of that name any more")
    let nothing: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
    let replacement = imp_implementationWithBlock(nothing)
    let original = method_setImplementation(method, replacement)
    defer {
      method_setImplementation(method, original)
      imp_removeBlock(replacement)
    }
    try events()
  }

  /// Seeded titles repeat across columns, so a copy is counted in its own column.
  private func firstColumn(holds title: String, times: Int) throws {
    let width = app.frame.width
    var count = 0
    for _ in 0..<10 {
      count = try texts().filter { $0.label == title && $0.frame.maxX < width / 2 }.count
      if count == times { return }
      Thread.sleep(forTimeInterval: 0.3)
    }
    XCTFail("\(title) is \(count) times in the first column, not \(times)")
  }

  /// The title of the top card of the first column: the first text under its header.
  private func firstCard() throws -> String {
    try see("Backlog")
    let all = try texts()
    let header = all.filter { $0.label == "Backlog" }.map(\.frame.maxY).max() ?? 0
    let width = app.frame.width
    let under = all.filter { $0.frame.minY > header && $0.frame.minX >= 0 && $0.frame.maxX < width / 2 }
      .min { $0.frame.minY < $1.frame.minY }
    return try XCTUnwrap(under, "no card").label
  }

  private func first(is title: String) throws {
    try waitFirst { $0 == title }
  }

  private func first(isNot title: String) throws {
    try waitFirst { $0 != title }
  }

  private func waitFirst(_ accept: (String) -> Bool) throws {
    var found = ""
    for _ in 0..<10 {
      found = try firstCard()
      if accept(found) { return }
      Thread.sleep(forTimeInterval: 0.3)
    }
    XCTFail("the first card stayed \(found)")
  }

  /// A column that is paged away has only its chip left among the texts on screen.
  private func onScreen(_ column: String, _ shown: Bool) throws {
    let width = app.frame.width
    for _ in 0..<10 {
      let visible = try texts().filter { $0.label == column && $0.frame.minX >= 0 && $0.frame.maxX <= width }.count
      if (visible == 2) == shown { return }
      Thread.sleep(forTimeInterval: 0.3)
    }
    XCTFail("\(column) column \(shown ? "not " : "still ")on screen")
  }

  /// Every text on the screen, from one snapshot: asking element by element races the recycling lists.
  private func texts() throws -> [(label: String, frame: CGRect)] {
    var found: [(label: String, frame: CGRect)] = []
    func walk(_ node: XCUIElementSnapshot) {
      if node.elementType == .staticText { found.append((node.label, node.frame)) }
      node.children.forEach(walk)
    }
    walk(try app.snapshot())
    return found
  }

  /// R1 to R6 on the app: few rows mounted, a held chart, find with its count, and a contents entry that jumps.
  private func reader(_ step: (String) throws -> Void) throws {
    app.tabBars.buttons["Reader"].tap()
    try see("Hold the chart to read a day")
    XCTAssertLessThan(mountedRows(), 8, "too many mounted rows")
    try step("reader-light")

    let chart = app.staticTexts["Hold the chart to read a day"].firstMatch
    chart.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: 170, dy: 110)).press(forDuration: 1)
    XCTAssertTrue(chart.waitForNonExistence(timeout: 5), "a held finger read no day")
    try step("chart")

    let field = app.searchFields.firstMatch
    field.tap()
    field.typeText("the compiler")
    let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 of ")).firstMatch
    XCTAssertTrue(count.waitForExistence(timeout: 10), "no find count")
    let total = count.label.dropFirst("1 of ".count)
    try step("find")
    app.staticTexts["Next"].firstMatch.tap()
    try see("2 of \(total)")
    try step("find-next")
    closeSearch()
    XCTAssertTrue(app.staticTexts["2 of \(total)"].waitForNonExistence(timeout: 5), "the find bar stayed")

    app.buttons["Table of Contents"].tap()
    let entry = app.staticTexts["Common Programming Concepts"].firstMatch
    XCTAssertTrue(entry.waitForExistence(timeout: 10), "no contents entry")
    try step("contents")
    entry.tap()
    let heading = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Common Programming Concepts")).firstMatch
    XCTAssertTrue(heading.waitForExistence(timeout: 10), "the contents entry did not jump")
    XCTAssertLessThan(mountedRows(), 8, "too many mounted rows")
    try step("jumped")
  }

  /// T1 to T5: each choice names the token set on show.
  private func theme(_ step: (String) throws -> Void) throws {
    app.tabBars.buttons["Theme"].tap()
    func pick(_ choice: String, _ set: String) throws {
      app.staticTexts[choice].firstMatch.tap()
      try see("Set: \(set)")
    }
    try pick("Light", "light, blue")
    try pick("Standard", "light, blue")
    try step("theme-light")
    try pick("Dark", "dark, blue")
    try step("theme-dark")
    try pick("Contrast", "dark-contrast, blue")
    try pick("violet", "dark-contrast, violet")
    try pick("Solid", "dark-contrast, violet")
    try pick("Compact", "dark-contrast, violet")
    try step("theme-contrast-violet-solid-compact")
    try pick("Follow", "dark, violet")
    app.tabBars.buttons["Reader"].tap()
    try step("reader-dark")
  }

  /// A row is one text view, whose value is its text; UIKit lists the paragraphs inside it as text views with a label alone.
  private func mountedRows() -> Int {
    app.textViews.matching(NSPredicate(format: "value != nil AND value != ''")).count
  }

  /// The X beside an active search field.
  private func closeSearch() {
    app.buttons.matching(NSPredicate(format: "label ==[c] 'close' OR label ==[c] 'cancel'")).firstMatch.tap()
  }

  /// R2 and R4 from a fresh launch: the chart and a highlighted code block in both schemes, and a selection with Copy.
  private func text(_ step: (String) throws -> Void) throws {
    app.terminate()
    app.launchArguments = ["--lab-goto", "reader"]
    app.launch()
    try see("Hold the chart to read a day")
    let paragraph = app.textViews.matching(NSPredicate(format: "label BEGINSWITH %@", "Welcome to")).firstMatch
    XCTAssertTrue(paragraph.waitForExistence(timeout: 10), "no first paragraph")
    paragraph.press(forDuration: 1.2)
    XCTAssertTrue(app.menuItems["Copy"].firstMatch.waitForExistence(timeout: 5), "no selection with Copy")
    try step("selected")
    func toggle() {
      app.buttons["Toggle Color Scheme"].firstMatch.tap()
      Thread.sleep(forTimeInterval: 1)
    }
    toggle()
    try step("chart-dark")
    toggle()
    for scheme in ["light", "dark"] {
      if scheme == "dark" { toggle() }
      let field = app.searchFields.firstMatch
      field.tap()
      field.typeText("let x = 5;")
      XCTAssertTrue(
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 of ")).firstMatch.waitForExistence(timeout: 10),
        "no find hit in code")
      Thread.sleep(forTimeInterval: 1)
      try step("code-\(scheme)")
      closeSearch()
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
