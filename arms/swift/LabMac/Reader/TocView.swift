import LabKit
import SwiftUI

/// R6: the headings as an outline; a row jumps to its heading.
struct TocView: View {
    let headings: [ReaderSection]
    let jump: (Int) -> Void

    var body: some View {
        List(headings) { heading in
            Button {
                jump(heading.id)
            } label: {
                Text(heading.title)
                    .fontWeight(heading.level == 1 ? .semibold : .regular)
                    .padding(.leading, heading.level == 1 ? 0 : BasaltTokens.rhythm1)
                    .frame(maxWidth: .infinity, minHeight: BasaltTokens.sizeHit, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .listStyle(.sidebar)
    }
}
