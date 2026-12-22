import AppKit
import LabKit
import SwiftUI
import Testing

@testable import LabMac

@MainActor
struct ActionsTests {
    @Test func everyActionHasItsOwnShortcut() {
        let shortcuts = LabAction.allCases.map { "\($0.modifiers.rawValue)-\($0.key)" }
        #expect(Set(shortcuts).count == LabAction.allCases.count)
    }

    @Test func theScreensAreCommandOneToFour() {
        let go: [LabAction] = [.photos, .board, .reader, .theme]
        #expect(go.map(\.title) == LabScreen.allCases.map(\.title))
        #expect(go.map(\.key) == ["1", "2", "3", "4"])
    }

    /// SH4 on the running app: every row of the table is a menu item with its shortcut.
    @Test func everyActionIsInTheMenuBar() async throws {
        try await Task.sleep(for: .seconds(1))
        func items(_ menu: NSMenu) -> [NSMenuItem] {
            menu.update()
            return menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) }
        }
        let all = items(try #require(NSApp.mainMenu))
        for action in LabAction.allCases {
            let item = all.first { $0.title == action.title && $0.keyEquivalent.lowercased() == String(action.key) }
            #expect(item != nil, "no menu item for \(action.title)")
        }
    }

    /// SH3: the menu bar extra is up.
    @Test func theMenuBarExtraIsInstalled() async throws {
        try await Task.sleep(for: .seconds(1))
        #expect(NSApp.windows.contains { $0.className.contains("StatusBar") })
    }
}
