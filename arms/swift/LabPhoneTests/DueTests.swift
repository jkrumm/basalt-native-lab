import Foundation
import LabCore
import LabKit
import Testing

@testable import LabPhone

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
    private func makeBoard(_ home: URL) throws -> BoardModel {
        let paths = LabPaths(arm: "swift-ios", environment: ["BASALT_LAB_HOME": home.path])
        let resources = try #require(Bundle.main.resourceURL)
        let core = try LabLibrary.open(
            paths: paths, port: LabPort(), manifest: resources.appending(path: "manifest.json"),
            reader: resources.appending(path: "reader")
        ).core
        return BoardModel(core: core)
    }

    private func scratch() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "lab-due-\(UUID().uuidString)")
    }

    @Test func thePendingRemindersFollowEveryChange() async throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = try makeBoard(home)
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
        let board = try makeBoard(home)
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
        #expect(try makeBoard(home).card(id)?.due == "2027-01-05")
    }

    @Test func theSearchSheetOffersEveryAction() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = try makeBoard(home)
        #expect(SearchCommand.allowed(on: board).isEmpty)
        board.selection = 1
        let commands = SearchCommand.allowed(on: board)
        #expect(Set(commands.map(\.action)) == Set(CardAction.allCases))
        #expect(commands.filter { $0.action == .move }.count == 3)
        board.edit(1)
        #expect(SearchCommand.allowed(on: board).isEmpty)
    }
}
