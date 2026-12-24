import LabKit
import SwiftUI

/// The find bar over the text; the field is the system's, so it composes with any input method.
struct FindBar: View {
    @Binding var query: String
    let count: Int
    let current: Int
    /// Grows with every tap of the Find button: the field takes the focus. Zero when the navigation search opened the bar,
    /// which keeps the focus there.
    let focusRequest: Int
    let step: (Int) -> Void
    let close: () -> Void

    @FocusState private var focused: Bool
    @Environment(\.labTheme) private var theme

    var body: some View {
        HStack(spacing: BasaltTokens.rhythm1) {
            TextField("Find in document", text: $query)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit { step(1) }
            Text(count == 0 ? (query.isEmpty ? "" : "No matches") : "\(current + 1) of \(count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
            Button("Find Previous", systemImage: "chevron.up") { step(-1) }
                .disabled(count == 0)
            Button("Find Next", systemImage: "chevron.down") { step(1) }
                .disabled(count == 0)
            Button("Done", systemImage: "xmark", action: close)
        }
        .labelStyle(.iconOnly)
        .padding(BasaltTokens.rhythm1)
        // T4, as the screen's other bars.
        .background(theme.glass == .solid ? AnyShapeStyle(theme.color(.canvas)) : AnyShapeStyle(.bar))
        .task(id: focusRequest) { if focusRequest > 0 { focused = true } }
    }
}
