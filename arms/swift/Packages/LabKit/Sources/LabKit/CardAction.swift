import SwiftUI

/// What an action needs to know to be allowed: the same question on every surface.
public struct CardActionContext: Sendable {
    public var onBoard: Bool
    public var hasCard: Bool
    /// A text field or the date control has the keyboard.
    public var typing: Bool

    public init(onBoard: Bool, hasCard: Bool, typing: Bool) {
        self.onBoard = onBoard
        self.hasCard = hasCard
        self.typing = typing
    }
}

/// Every card action, declared once: its id, title, shortcut and when it is allowed. The context menu, the Mac menu bar,
/// the palette and search sheet and the shortcuts all read this list. `CaseIterable` order is menu order.
public enum CardAction: String, CaseIterable, Identifiable, Sendable {
    case rename, setEstimate, setDue, sort, duplicate, delete, move, moveUp, moveDown, moveLeft, moveRight

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .rename: "Edit Card Title"
        case .setEstimate: "Edit Estimate"
        case .setDue: "Set Due Date…"
        case .sort: "Sort by Estimate"
        case .duplicate: "Duplicate Card"
        case .delete: "Delete Card"
        case .move: "Move to"
        case .moveUp: "Move Card Up"
        case .moveDown: "Move Card Down"
        case .moveLeft: "Move Card Left"
        case .moveRight: "Move Card Right"
        }
    }

    /// The shortcut; `move` has none, it is the submenu of the columns.
    public var shortcut: (key: Character, modifiers: EventModifiers)? {
        switch self {
        case .rename: (KeyEquivalent.return.character, .command)
        case .setEstimate: ("e", .command)
        case .setDue: ("u", [.command, .shift])
        case .sort: ("e", [.command, .shift])
        case .duplicate: ("d", .command)
        case .delete: (KeyEquivalent.delete.character, .command)
        case .move: nil
        case .moveUp: (KeyEquivalent.upArrow.character, [.command, .option])
        case .moveDown: (KeyEquivalent.downArrow.character, [.command, .option])
        case .moveLeft: (KeyEquivalent.leftArrow.character, [.command, .option])
        case .moveRight: (KeyEquivalent.rightArrow.character, [.command, .option])
        }
    }

    /// Every action needs a card on the board and a free keyboard.
    public func isAllowed(in context: CardActionContext) -> Bool {
        context.onBoard && context.hasCard && !context.typing
    }
}
