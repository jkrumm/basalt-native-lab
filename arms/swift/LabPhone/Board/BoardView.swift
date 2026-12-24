import LabCore
import LabKit
import SwiftUI

/// B1: the four columns as horizontal pages under a row of chips, which page to a column and take a dropped card.
struct BoardView: View {
    let model: PhoneModel
    @Environment(\.undoManager) private var undoManager

    private var board: BoardModel { model.board }

    var body: some View {
        VStack(spacing: 8) {
            chips
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(board.columns, id: \.id) { column in
                        ColumnView(model: model, column: column, cards: shown(column))
                            .padding(.horizontal, 4)
                            .containerRelativeFrame(.horizontal) { width, _ in
                                width / CGFloat(BoardModel.columnsPerPage)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: page, anchor: .leading)
            .scrollIndicators(.hidden)
        }
        .padding(.top, 8)
        .background(Color(uiColor: BasaltTokens.Surface.canvas))
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("Undo", systemImage: "arrow.uturn.backward") { board.undoManager?.undo() }
                    .disabled(board.undoSteps == 0)
                Button("Redo", systemImage: "arrow.uturn.forward") { board.undoManager?.redo() }
                    .disabled(board.redoSteps == 0)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Search Cards", systemImage: "magnifyingglass") {
                    model.react {
                        board.commitEdit()
                        board.search = CardSearch()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)
            }
        }
        .detailSheet(item: search) { _ in
            SearchSheet(model: model)
        }
        .alert("Board Change Failed", isPresented: failed) {
        } message: {
            Text(board.failure ?? "")
        }
        .onAppear { board.undoManager = undoManager }
        .onChange(of: undoManager) { board.undoManager = undoManager }
        .onDisappear { board.commitEdit() }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(board.columns, id: \.id) { column in
                Button {
                    model.react { withAnimation(Motion.selection) { board.show(column: column.id) } }
                } label: {
                    Text(column.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(board.isOnPage(column.id) ? .accentColor : .secondary)
                .dropDestination(for: CardDrag.self) { items, _ in
                    guard let item = items.first else { return }
                    model.react {
                        board.drop(item.id, on: column)
                        board.show(column: column.id)
                    }
                }
                .accessibilityAddTraits(board.isOnPage(column.id) ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
    }

    private var page: Binding<UInt32?> {
        Binding {
            board.page
        } set: { page in
            board.page = page
        }
    }

    private var search: Binding<CardSearch?> {
        Binding {
            board.search
        } set: { search in
            board.search = search
        }
    }

    private var failed: Binding<Bool> {
        Binding {
            board.failure != nil
        } set: { shown in
            if !shown { board.failure = nil }
        }
    }

    /// The navigation bar's search field filters the titles (SH2).
    private func shown(_ column: Column) -> [Card] {
        let cards = board.cards[column.id] ?? []
        guard !model.searchText.isEmpty else { return cards }
        return cards.filter { $0.title.localizedStandardContains(model.searchText) }
    }
}
