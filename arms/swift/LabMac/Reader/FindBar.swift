import LabKit
import SwiftUI

/// The find bar over the text; the field is the system's, so it composes with any input method.
struct FindBar: View {
    @Binding var query: String
    let count: Int
    let current: Int
    /// Grows with every find command: the field takes the focus again.
    let focusRequest: Int
    let step: (Int) -> Void
    let close: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: BasaltTokens.rhythm1) {
            TextField("Find in document", text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                .focused($focused)
                .onSubmit { step(1) }
            Text(count == 0 ? (query.isEmpty ? "" : "No matches") : "\(current + 1) of \(count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer()
            Button("Find Previous", systemImage: "chevron.up") { step(-1) }
                .disabled(count == 0)
            Button("Find Next", systemImage: "chevron.down") { step(1) }
                .disabled(count == 0)
            Button("Done", action: close)
        }
        .labelStyle(.iconOnly)
        .padding(BasaltTokens.rhythm1)
        .background(.bar)
        .onExitCommand(perform: close)
        .task(id: focusRequest) { focused = true }
    }
}
