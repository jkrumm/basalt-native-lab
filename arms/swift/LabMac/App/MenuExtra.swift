import SwiftUI

/// SH3: the counts, Open and Quit.
struct MenuExtra: View {
    let model: AppModel

    var body: some View {
        if let library = model.library {
            Text(library.summary(cards: model.board.cardCount))
            Divider()
        }
        ActionButton(model: model, action: .showWindow)
        ActionButton(model: model, action: .quit)
    }
}
