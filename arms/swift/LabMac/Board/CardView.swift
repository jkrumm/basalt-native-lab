import CoreTransferable
import LabCore
import LabKit
import SwiftUI
import UniformTypeIdentifiers

/// What a drag carries: the card's id.
struct CardDrag: Codable, Transferable {
    let id: UInt32

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .labCard)
    }
}

extension UTType {
    /// Declared in project.yml.
    nonisolated static let labCard = UTType(exportedAs: "com.jkrumm.basaltlab.card")
}

/// One card: a click selects, a double click edits the title, a drag moves it (B2, B3, B5).
struct CardView: View {
    let model: AppModel
    let card: Card
    @FocusState private var typing: Bool
    @FocusState private var scoring: Bool

    private var board: BoardModel { model.board }
    private var editing: Bool { board.editing == card.id }
    private var editingTitle: Bool { editing && !board.editingEstimate }
    private var selected: Bool { board.selection == card.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
            Text(card.body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
            HStack {
                Text(card.label)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: .rect(cornerRadius: BasaltTokens.radiusChip))
                Spacer()
                estimate
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: BasaltTokens.Surface.card), in: shape)
        .overlay { shape.strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2) }
        .animation(Motion.selection, value: selected)
        .contentShape(shape)
        .gesture(TapGesture(count: 2).onEnded { model.react { board.edit(card.id) } })
        .simultaneousGesture(
            TapGesture().onEnded {
                guard !editing else { return }
                model.react {
                    board.commitEdit()
                    board.selection = card.id
                }
            }
        )
        .draggable(CardDrag(id: card.id))
        .contextMenu {
            Menu("Move to") {
                ForEach(board.columns, id: \.id) { column in
                    Button(column.title) {
                        model.react { board.move(card.id, to: column.id, at: board.cards[column.id]?.count ?? 0) }
                    }
                    .disabled(column.id == card.columnId)
                }
            }
            Button("Duplicate") { model.react { board.duplicate(card.id) } }
            Button("Delete", role: .destructive) { model.react { board.delete(card.id) } }
        }
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BasaltTokens.radiusInset)
    }

    @ViewBuilder private var title: some View {
        if editingTitle {
            TextField("Title", text: draft)
                .textFieldStyle(.plain)
                .font(.body.weight(.medium))
                .focused($typing)
                .onAppear { typing = true }
                .onSubmit { model.react { board.commitEdit() } }
                .onExitCommand { model.react { board.cancelEdit() } }
                .onChange(of: typing) {
                    if !typing && editingTitle { model.react { board.commitEdit() } }
                }
        } else {
            Text(card.title)
                .font(.body.weight(.medium))
                .lineLimit(1)
        }
    }

    /// C1: the badge; a click turns it into a field.
    @ViewBuilder private var estimate: some View {
        if editing && board.editingEstimate {
            TextField("Estimate", text: estimateDraft)
                .textFieldStyle(.plain)
                .font(.caption.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(width: 32)
                .focused($scoring)
                .onAppear { scoring = true }
                .onSubmit { model.react { board.commitEdit() } }
                .onExitCommand { model.react { board.cancelEdit() } }
                .onChange(of: scoring) {
                    if !scoring && editing && board.editingEstimate { model.react { board.commitEdit() } }
                }
        } else {
            Button {
                model.react { board.editEstimate(card.id) }
            } label: {
                Text(card.estimate.map { String($0) } ?? "–")
                    .font(.caption.monospacedDigit())
                    .frame(minWidth: 16)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(card.estimate.map { "Estimate \($0)" } ?? "No estimate")
        }
    }

    private var estimateDraft: Binding<String> {
        Binding {
            board.estimateDraft
        } set: { text in
            model.react { board.estimateDraft = text }
        }
    }

    private var draft: Binding<String> {
        Binding {
            board.draft
        } set: { text in
            model.react { board.draft = text }
        }
    }
}
