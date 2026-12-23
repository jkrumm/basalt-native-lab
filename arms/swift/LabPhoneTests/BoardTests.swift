import Foundation
import LabCore
import LabKit
import Testing

@testable import LabPhone

@MainActor
struct BoardTests {
    /// A seeded core in a directory of its own.
    private func open(_ home: URL) throws -> Core {
        let paths = LabPaths(arm: "swift-ios", environment: ["BASALT_LAB_HOME": home.path])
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

        #expect((board.undoSteps, board.redoSteps) == (2, 0))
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
        #expect((board.undoSteps, board.redoSteps) == (2, 0))
    }

    @Test func tappingTheSelectedCardEditsIt() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let card = try #require(board.cards[board.columns[0].id]?.first)

        board.tap(card.id)
        #expect((board.selection, board.editing) == (card.id, nil))
        board.tap(card.id)
        #expect(board.editing == card.id)
    }

    @Test func openingACardPagesToItsColumn() throws {
        let home = scratch()
        defer { try? FileManager.default.removeItem(at: home) }
        let board = BoardModel(core: try open(home))
        let card = try #require(board.cards[board.columns[3].id]?.last)

        board.open(card.id)

        #expect(board.page == board.columns[2].id)
        #expect(board.isOnPage(card.columnId) && !board.isOnPage(board.columns[0].id))
        #expect(board.reveal == card.id)
    }
}
