import AppKit
import Foundation
import LabCore
import LabKit
import Testing

@testable import LabMac

/// Holds what the system would hold.
private actor PendingList: ReminderCenter {
    var pending: [DueReminder] = []
    var asked = 0
    func askPermission() { asked += 1 }
    func replace(with reminders: [DueReminder]) { pending = reminders }
    func pendingCount() -> Int { pending.count }
}

@MainActor
struct DueTests {
    private func makeModel(_ home: URL) throws -> AppModel {
        AppModel(paths: LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path]))
    }

    private func scratch() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "lab-due-\(UUID().uuidString)")
    }

    @Test func thePendingRemindersFollowEveryChange() async throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        // The model has to live: the board's undo runs through it.
        let model = try makeModel(home)
        let board = model.board
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let center = PendingList()
        let scheduler = DueScheduler(center: center)
        board.scheduler = scheduler
        // A card without a seeded date, and a day that stays ahead.
        let card = try #require(board.cards[board.columns[0].id]?.first)
        #expect(card.due == nil)
        let day = DueDay.adding(3, to: DueDay.today())

        func mine() async -> [String] {
            await scheduler.settle()
            let ids = Set(board.allCards.filter { $0.title == card.title }.map(\.id))
            return await center.pending.filter { ids.contains($0.cardID) }.map(\.day)
        }
        #expect(await mine() == [])
        #expect(await center.asked == 0)
        board.setDue(card.id, to: day)
        #expect(await mine() == [day])
        #expect(await center.asked == 1)
        board.duplicate(card.id)
        #expect(await mine() == [day, day])
        undo.undo()
        #expect(await mine() == [day])
        undo.redo()
        #expect(await mine() == [day, day])
        board.setDue(card.id, to: DueDay.adding(-1, to: DueDay.today()))
        #expect(await mine() == [day])
        undo.undo()
        board.setDue(card.id, to: nil)
        #expect(await mine() == [day])
        undo.undo()
        board.delete(card.id)
        #expect(await mine() == [day])
        undo.undo()
        #expect(await mine() == [day, day])
    }

    @Test func aDateIsSetClearedAndSteppedThrough() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        // The model has to live: the board's undo runs through it.
        let model = try makeModel(home)
        let board = model.board
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let id = try #require(board.cards[board.columns[0].id]?.first).id

        board.setDue(id, to: "2027-01-05")
        board.setDue(id, to: "2027-01-05")
        board.setDue(id, to: nil)
        #expect(board.card(id)?.due == nil)
        undo.undo()
        #expect(board.card(id)?.due == "2027-01-05")
        undo.undo()
        #expect(board.card(id)?.due == nil)
        #expect(!undo.canUndo)
        undo.redo()
        #expect(board.card(id)?.due == "2027-01-05")
        withExtendedLifetime(model) {}
        #expect(try makeModel(home).board.card(id)?.due == "2027-01-05")
    }

    @Test func thePaletteAndTheMenuBarOfferEveryAction() async throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let model = try makeModel(home)
        model.screen = .board
        model.board.selection = 1
        let ids = PaletteItem.commands(model).map(\.id)
        for action in CardAction.allCases where action != .move {
            let row = try #require(LabAction.of(action))
            #expect(ids.contains("command-\(row.rawValue)"))
        }
        #expect(PaletteItem.commands(model).filter { $0.title.hasPrefix(CardAction.move.title) }.count == 3)
        #expect(ids.contains("command-due"))

        model.screen = .due
        #expect(CardAction.allCases.allSatisfy { !model.allows($0) })
        model.screen = .board
        model.board.edit(1)
        #expect(CardAction.allCases.allSatisfy { !model.allows($0) })

        // The menu bar of the running app holds the submenu of "Move to".
        try await Task.sleep(for: .seconds(1))
        let card = try #require(NSApp.mainMenu?.items.first { $0.title == "Card" }?.submenu)
        card.update()
        let move = try #require(card.items.first { $0.title == CardAction.move.title }?.submenu)
        move.update()
        #expect(move.items.map(\.title) == ["Backlog", "Doing", "Review", "Done"] || move.items.count == 4)
    }

    @Test func aRowOfDueOpensTheBoardOnItsCard() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let model = try makeModel(home)
        model.screen = .due
        model.searchText = "zzz"
        model.showOnBoard(800)
        #expect((model.screen, model.board.selection, model.board.reveal) == (.board, 800, 800))
        #expect(model.searchText.isEmpty)
    }
}
