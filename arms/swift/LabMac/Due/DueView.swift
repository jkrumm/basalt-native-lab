import LabCore
import LabKit
import SwiftUI

/// Every card with a due date, grouped by how soon it is due.
struct DueView: View {
    let model: AppModel

    private var board: BoardModel { model.board }

    var body: some View {
        let sections = DueGroup.sections(board.allCards)
        let names = Dictionary(uniqueKeysWithValues: board.columns.map { ($0.id, $0.title) })
        List {
            ForEach(sections) { section in
                Section(section.id.title) {
                    ForEach(section.cards, id: \.id) { card in
                        Button {
                            model.showOnBoard(card.id)
                        } label: {
                            HStack {
                                Text(card.title).lineLimit(1)
                                Spacer()
                                Text(names[card.columnId] ?? "").foregroundStyle(.secondary)
                                if let day = card.due { DueBadge(day: day) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .overlay {
            if sections.isEmpty { ContentUnavailableView("No Dated Cards", systemImage: LabScreen.due.symbol) }
        }
    }
}
