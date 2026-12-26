import LabCore
import SwiftUI

extension Color {
    /// The danger colour role of the tokens.
    public static var labDanger: Color {
        #if os(macOS)
            Color(nsColor: BasaltTokens.Status.bad)
        #else
            Color(uiColor: BasaltTokens.Status.bad)
        #endif
    }
}

/// A card's due day; a day before today takes the danger colour.
public struct DueBadge: View {
    let day: String

    public init(day: String) {
        self.day = day
    }

    public var body: some View {
        Text(DueDay.label(day))
            .font(.caption.monospacedDigit())
            .foregroundStyle(day < DueDay.today() ? Color.labDanger : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(.quaternary, in: .capsule)
    }
}

/// The card whose date control is open.
public struct DueTarget: Identifiable, Sendable {
    public let id: UInt32

    public init(id: UInt32) {
        self.id = id
    }
}

/// The platform's date control for one card: set, change or clear.
public struct DueSheet: View {
    let title: String
    let due: String?
    let set: (String) -> Void
    let clear: () -> Void
    let cancel: () -> Void
    @State private var date: Date

    public init(
        title: String, due: String?, set: @escaping (String) -> Void, clear: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) {
        self.title = title
        self.due = due
        self.set = set
        self.clear = clear
        self.cancel = cancel
        _date = State(initialValue: due.flatMap { DueDay.date($0) } ?? .now)
    }

    public var body: some View {
        VStack(spacing: 12) {
            Text(title).font(.headline).lineLimit(1)
            DatePicker("Due date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                if due != nil {
                    Button("Clear Due Date", role: .destructive, action: clear)
                }
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Set Due Date") { set(DueDay.string(date)) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(minWidth: 280)
    }
}

/// The context menu of a card, built from the one declaration.
public struct CardActionMenu: View {
    let columns: [Column]
    let cardColumn: UInt32
    let isAllowed: (CardAction) -> Bool
    let perform: (CardAction) -> Void
    let moveTo: (UInt32) -> Void

    public init(
        columns: [Column], cardColumn: UInt32, isAllowed: @escaping (CardAction) -> Bool,
        perform: @escaping (CardAction) -> Void, moveTo: @escaping (UInt32) -> Void
    ) {
        self.columns = columns
        self.cardColumn = cardColumn
        self.isAllowed = isAllowed
        self.perform = perform
        self.moveTo = moveTo
    }

    public var body: some View {
        ForEach(CardAction.allCases) { action in
            if action == .move {
                Menu(action.title) {
                    ForEach(columns, id: \.id) { column in
                        Button(column.title) { moveTo(column.id) }
                            .disabled(column.id == cardColumn || !isAllowed(action))
                    }
                }
            } else {
                Button(action.title, role: action == .delete ? .destructive : nil) { perform(action) }
                    .disabled(!isAllowed(action))
            }
        }
    }
}
