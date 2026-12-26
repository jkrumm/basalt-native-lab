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
            // A board that appears with a card to show (a row of "Due") has its column scrolled here, its card in the
            // column.
            .task {
                if let card = board.card(board.selection) { proxy.scrollTo(card.columnId) }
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
        .overlay(alignment: .top) {
            if board.paletteOpen { Palette(model: model) }
        }
        .alert("Board Change Failed", isPresented: failed) {
        } message: {
            Text(board.failure ?? "")
        }
        .onAppear { board.undoManager = undoManager }
        .onChange(of: undoManager) { board.undoManager = undoManager }
        .sheet(item: duePicking) { target in
            if let card = board.card(target.id) {
                DueSheet(
                    title: card.title, due: card.due,
                    set: { day in close { board.setDue(card.id, to: day) } },
                    clear: { close { board.setDue(card.id, to: nil) } },
                    cancel: { close {} })
            }
        }
        .onDisappear {
            board.commitEdit()
            board.paletteOpen = false
            board.duePicking = nil
        }
    }

    private var duePicking: Binding<DueTarget?> {
        Binding {
            board.duePicking.map(DueTarget.init)
        } set: { target in
            board.duePicking = target?.id
        }
    }

    private func close(_ change: () -> Void) {
        model.react {
            board.duePicking = nil
            change()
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
