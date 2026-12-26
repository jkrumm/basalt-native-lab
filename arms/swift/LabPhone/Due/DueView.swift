import LabCore
import LabKit
import SwiftUI

/// Every card with a due date, grouped by how soon it is due. Copied from the Mac arm: each platform keeps its own.
struct DueView: View {
    let model: PhoneModel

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
                            LabeledContent {
                                if let day = card.due { DueBadge(day: day) }
                            } label: {
                                Text(card.title).lineLimit(1)
                                Text(names[card.columnId] ?? "")
                            }
                            .contentShape(.rect)
                        }
                        .tint(.primary)
                    }
                }
            }
        }
        .overlay {
            if sections.isEmpty { ContentUnavailableView("No Dated Cards", systemImage: LabScreen.due.symbol) }
        }
    }
}
