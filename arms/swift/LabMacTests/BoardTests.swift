import Foundation
import LabCore
import LabKit
import Testing

@testable import LabMac

@MainActor
struct BoardTests {
    /// A seeded core in a directory of its own.
    private func open(_ home: URL) throws -> Core {
        let paths = LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path])
        let resources = try #require(Bundle.main.resourceURL)
        return try LabLibrary.open(
            paths: paths, port: LabPort(), manifest: resources.appending(path: "manifest.json"),
            reader: resources.appending(path: "reader")
        ).core
    }

    private func scratch() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "lab-board-\(UUID().uuidString)")
    }

    @Test func boardMovePersists() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let (first, second) = (board.columns[0].id, board.columns[1].id)
        let card = try #require(board.cards[first]?.first)

        board.move(card.id, to: second, at: 3)

        let reopened = BoardModel(core: try open(home))
        #expect(reopened.cards[second]?[3].id == card.id)
        #expect(reopened.cards[first]?.count == 199)
        #expect(reopened.cards[second]?.count == 201)
    }

    @Test func estimateBadgeEditSort() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let core = try open(home)
        let board = BoardModel(core: core)
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let column = board.columns[0].id
        let ids = board.ordered(column).map(\.id)
        for id in ids { try core.setCardEstimate(id: id, estimate: nil) }
        board.reload()

        func enter(_ text: String, on id: UInt32) {
            board.editEstimate(id)
            board.estimateDraft = text
            board.commitEdit()
        }
        enter("5", on: ids[1])
        enter("20", on: ids[2])
        enter("5", on: ids[3])
        enter("-2", on: ids[4])
        enter("many", on: ids[1])
        #expect(board.card(ids[1])?.estimate == 5)
        #expect(board.card(ids[2])?.estimate == 13)
        #expect(board.card(ids[4])?.estimate == 0)

        board.sortedColumns = [column]
        let sorted = [ids[2], ids[1], ids[3], ids[4], ids[0], ids[5]]
        #expect(board.ordered(column).prefix(6).map(\.id) == sorted)
        #expect(BoardModel(core: try open(home)).card(ids[2])?.estimate == 13)
        // A move within a sorted column changes nothing; a delete selects the next card shown.
        board.move(ids[2], to: column, at: 3)
        #expect(board.card(ids[2])?.position == 2)
        board.selection = ids[2]
        board.delete(ids[2])
        #expect(board.selection == ids[1])
        undo.undo()

        enter("", on: ids[2])
        #expect(board.card(ids[2])?.estimate == nil)
        undo.undo()
        #expect(board.card(ids[2])?.estimate == 13)
    }

    /// SH3: the menu bar extra's card count is the board's.
    @Test func cardCountFollowsTheBoard() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let card = try #require(board.cards[board.columns[0].id]?.first)
        #expect(board.cardCount == 800)

        board.duplicate(card.id)
        #expect(board.cardCount == 801)
        board.delete(card.id)
        #expect(board.cardCount == 800)
        undo.undo()
        #expect(board.cardCount == 801)
        undo.redo()
        #expect(board.cardCount == 800)
    }

    @Test func boardUndoRedo() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let column = board.columns[0].id
        let card = try #require(board.cards[column]?.first)

        board.edit(card.id)
        board.draft = "Renamed"
        board.commitEdit()
        board.delete(card.id)
        // Changes that change nothing register nothing.
        let top = try #require(board.cards[column]?.first)
        board.move(top.id, to: column, at: 0)
        board.edit(top.id)
        board.commitEdit()

        undo.undo()
        #expect(board.card(card.id)?.title == "Renamed")
        undo.undo()
        #expect(board.card(card.id)?.title == card.title)
        #expect(!undo.canUndo)
        undo.redo()
        #expect(board.card(card.id)?.title == "Renamed")
        undo.redo()
        #expect(board.card(card.id) == nil)
        #expect(!undo.canRedo)
    }

    @Test func undoStopsWhereTheCoreHistoryEnds() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let undo = UndoManager()
        undo.groupsByEvent = false
        board.undoManager = undo
        let card = try #require(board.cards[board.columns[0].id]?.first)

        for round in 0...BoardModel.historyDepth {
            board.edit(card.id)
            board.draft = "Title \(round)"
            board.commitEdit()
        }
        var steps = 0
        while undo.canUndo {
            undo.undo()
            steps += 1
        }

        #expect(steps == BoardModel.historyDepth)
        #expect(board.card(card.id)?.title == "Title 0")
        undo.redo()
        #expect(board.card(card.id)?.title == "Title 1")
    }

    @Test func theOpenPaletteStillListsTheCardActions() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let model = AppModel(paths: LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path]))
        model.screen = .board
        model.board.selection = 1
        model.board.paletteOpen = true

        #expect(model.isAvailable(.duplicateCard))
        #expect(!model.isEnabled(.duplicateCard))
    }

    @Test func thePaletteMatchesWordsAsRunsOrInOrder() throws {
        let exact = try #require(FuzzyMatch.score("review native grid", in: "Review native grid"))
        let loose = try #require(FuzzyMatch.score("rvw grd", in: "Review native grid"))
        #expect(exact > loose)
        #expect(FuzzyMatch.score("zebra", in: "Review native grid") == nil)
        let partial = try #require(FuzzyMatch.score("review native grid", in: "Review stale grid"))
        #expect(exact > partial)
    }
}
