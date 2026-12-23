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
