import LabCore
import LabKit
import SwiftUI

/// B1: the four columns side by side, with the palette over them.
struct BoardView: View {
    let model: AppModel
    @Environment(\.undoManager) private var undoManager
    @FocusState private var focused: Bool

    private var board: BoardModel { model.board }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(board.columns, id: \.id) { column in
                        ColumnView(model: model, column: column, cards: shown(column))
                            .id(column.id)
                    }
                }
                .padding(12)
            }
            .onChange(of: board.reveal) {
                if let card = board.card(board.reveal) { proxy.scrollTo(card.columnId) }
            }
        }
        .background(Color(nsColor: BasaltTokens.Surface.canvas))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.return) {
            guard board.editing == nil, !board.paletteOpen, let id = board.selection else { return .ignored }
            model.react { board.edit(id) }
            return .handled
        }
        .onChange(of: board.selection) { if board.editing == nil { focused = true } }
        .onChange(of: board.editing) { if board.editing == nil { focused = true } }
        .onChange(of: board.paletteOpen) { if !board.paletteOpen, board.editing == nil { focused = true } }
        .overlay(alignment: .top) {
            if board.paletteOpen { Palette(model: model) }
        }
        .alert("Board Change Failed", isPresented: failed) {
        } message: {
            Text(board.failure ?? "")
        }
        .onAppear { board.undoManager = undoManager }
        .onChange(of: undoManager) { board.undoManager = undoManager }
        .onDisappear {
            board.commitEdit()
            board.paletteOpen = false
        }
    }

    private var failed: Binding<Bool> {
        Binding {
            board.failure != nil
        } set: { shown in
            if !shown { board.failure = nil }
        }
    }

    /// The toolbar's search filters the titles (SH2).
    private func shown(_ column: Column) -> [Card] {
        let cards = board.ordered(column.id)
        guard !model.searchText.isEmpty else { return cards }
        return cards.filter { $0.title.localizedStandardContains(model.searchText) }
    }
}
