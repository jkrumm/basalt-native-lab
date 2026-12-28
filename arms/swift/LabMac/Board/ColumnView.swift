import LabCore
import LabKit
import SwiftUI

/// One column: its title and count, and its cards in a lazy vertical scroller.
struct ColumnView: View {
    let model: AppModel
    let column: Column
    let cards: [Card]

    private var board: BoardModel { model.board }

    private var sorted: Binding<Bool> {
        Binding {
            board.sortedColumns.contains(column.id)
        } set: { on in
            model.react {
                if on { board.sortedColumns.insert(column.id) } else { board.sortedColumns.remove(column.id) }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(column.title).font(.headline)
                Spacer()
                Text(LabLibrary.grouped(cards.count)).font(.subheadline).foregroundStyle(.secondary)
                Menu {
                    Toggle("Sort by estimate", isOn: sorted)
                } label: {
                    Label("Column Menu", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .frame(minWidth: 24, minHeight: 24)
                .contentShape([.interaction, .accessibility], Rectangle())
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    // The rows touch, so a drop between two cards lands on a card and not on the column.
                    LazyVStack(spacing: 0) {
                        ForEach(cards, id: \.id) { card in
                            CardView(model: model, card: card)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .contentShape(.rect)
                                .dropDestination(for: CardDrag.self) { items, _ in
                                    guard let item = items.first else { return }
                                    model.react { board.drop(item.id, on: card) }
                                }
                        }
                    }
                }
                .onChange(of: board.reveal, initial: true) {
                    guard let id = board.reveal, cards.contains(where: { $0.id == id }) else { return }
                    proxy.scrollTo(id)
                    board.reveal = nil
                }
            }
        }
        .frame(width: 248)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(column.title)
        .background(
            Color(nsColor: BasaltTokens.Surface.inset),
            in: .rect(cornerRadius: BasaltTokens.radiusCard)
        )
        .contentShape(.rect)
        .dropDestination(for: CardDrag.self) { items, _ in
            guard let item = items.first else { return }
            model.react { board.drop(item.id, on: column) }
        }
    }
}
