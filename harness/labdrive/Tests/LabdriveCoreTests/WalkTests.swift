import Testing
@testable import LabdriveCore

@Suite struct WalkTests {
    @Test func onlyLabAppsAndTheNotificationCenter() {
        #expect(Walk.allows("com.jkrumm.basaltlab.swift.mac"))
        #expect(Walk.allows("com.apple.notificationcenterui"))
        #expect(!Walk.allows("com.apple.systempreferences"))
        #expect(!Walk.allows("com.jkrumm.basaltlabx"))
    }

    @Test func stepsTakeExactlyTheirWords() throws {
        #expect(try Walk(["click", "10", "20"], right: true) == .click(x: 10, y: 20, right: true, count: 1))
        #expect(try Walk(["drag", "1", "2", "3", "4"]) == .drag(fromX: 1, fromY: 2, toX: 3, toY: 4))
        #expect(try Walk(["key", "cmd+5"]) == .key([try KeyCombo("cmd+5")]))
        #expect(throws: LabError.self) { try Walk(["click", "10"]) }
        #expect(throws: LabError.self) { try Walk(["tree"], right: true) }
        #expect(throws: LabError.self) { try Walk(["type", "a", "b"]) }
        #expect(throws: LabError.self) { try Walk([]) }
    }
}
