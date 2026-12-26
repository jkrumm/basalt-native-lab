import LabCore
import LabKit
import SwiftUI

/// The one action table (SH4): every action has its menu, its title and its shortcut here, and nowhere else.
enum LabAction: String, CaseIterable, Identifiable {
    case photos, board, reader, theme, openPhoto, closePhoto, previousPhoto, nextPhoto, actualSize, photoInfo, find,
        findNext, findPrevious, toggleScheme, cycleContrast, nextAccent,
        toggleGlass, cycleDensity, showWindow, runMeasurement, quit
    case palette, editCard, editEstimate, sortByEstimate, duplicateCard, deleteCard, moveCardUp, moveCardDown,
        moveCardLeft, moveCardRight
    case due, setDue

    /// The card action this row is: its title, shortcut and condition are that declaration's.
    var cardAction: CardAction? {
        switch self {
        case .editCard: .rename
        case .editEstimate: .setEstimate
        case .setDue: .setDue
        case .sortByEstimate: .sort
        case .duplicateCard: .duplicate
        case .deleteCard: .delete
        case .moveCardUp: .moveUp
        case .moveCardDown: .moveDown
        case .moveCardLeft: .moveLeft
        case .moveCardRight: .moveRight
        default: nil
        }
    }

    static func of(_ action: CardAction) -> LabAction? {
        allCases.first { $0.cardAction == action }
    }

    var id: String { rawValue }

    /// The actions of the Photos screen, off while another one shows.
    var isForPhotos: Bool {
        [.openPhoto, .closePhoto, .previousPhoto, .nextPhoto, .actualSize, .photoInfo].contains(self)
    }

    var title: String {
        if let cardAction { return cardAction.title }
        return switch self {
        case .photos: LabScreen.photos.title
        case .board: LabScreen.board.title
        case .reader: LabScreen.reader.title
        case .theme: LabScreen.theme.title
        case .due: LabScreen.due.title
        case .openPhoto: "Open Photo"
        case .closePhoto: "Close Photo"
        case .previousPhoto: "Previous Photo"
        case .nextPhoto: "Next Photo"
        case .actualSize: "Toggle Actual Size"
        case .photoInfo: "Photo Info"
        case .find: "Find"
        case .findNext: "Find Next"
        case .findPrevious: "Find Previous"
        case .toggleScheme: "Toggle Color Scheme"
        case .cycleContrast: "Cycle Contrast"
        case .nextAccent: "Next Accent"
        case .toggleGlass: "Toggle Glass"
        case .cycleDensity: "Cycle Density"
        case .showWindow: "Open Basalt Lab"
        case .runMeasurement: "Run Measurement"
        case .quit: "Quit Basalt Lab"
        case .palette: "Command Palette"
        case .editCard, .editEstimate, .setDue, .sortByEstimate, .duplicateCard, .deleteCard, .moveCardUp,
            .moveCardDown, .moveCardLeft, .moveCardRight:
            rawValue  // a card action has returned above
        }
    }

    var key: Character {
        if let shortcut = cardAction?.shortcut { return shortcut.key }
        return switch self {
        case .photos: "1"
        case .board: "2"
        case .reader: "3"
        case .theme: "4"
        case .due: "5"
        case .openPhoto: KeyEquivalent.downArrow.character
        case .closePhoto: KeyEquivalent.upArrow.character
        case .previousPhoto: KeyEquivalent.leftArrow.character
        case .nextPhoto: KeyEquivalent.rightArrow.character
        case .actualSize: "9"
        case .photoInfo: "i"
        case .find: "f"
        case .findNext, .findPrevious: "g"
        case .toggleScheme: "l"
        case .cycleContrast: "k"
        case .nextAccent: "a"
        case .toggleGlass: "g"
        case .cycleDensity: "d"
        case .showWindow: "0"
        case .runMeasurement: "r"
        case .quit: "q"
        case .palette: "k"
        case .editCard, .editEstimate, .setDue, .sortByEstimate, .duplicateCard, .deleteCard, .moveCardUp,
            .moveCardDown, .moveCardLeft, .moveCardRight:
            " "  // a card action has returned above
        }
    }

    var modifiers: EventModifiers {
        if let shortcut = cardAction?.shortcut { return shortcut.modifiers }
        return switch self {
        case .toggleScheme, .toggleGlass: [.command, .option]
        case .findPrevious, .cycleContrast, .nextAccent, .cycleDensity, .runMeasurement: [.command, .shift]
        default: .command
        }
    }
}

/// A menu item for one row of the table.
struct ActionButton: View {
    let model: AppModel
    let action: LabAction
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(action.title) {
            if action == .showWindow {
                openWindow(id: "main")
                NSApp.activate()
            } else {
                model.perform(action)
            }
        }
        .keyboardShortcut(KeyEquivalent(action.key), modifiers: action.modifiers)
        .disabled(!model.isEnabled(action))
    }
}

struct LabCommands: Commands {
    let model: AppModel

    var body: some Commands {
        // The sidebar does not collapse (FixedSidebar), so the system's item for it goes.
        CommandGroup(replacing: .sidebar) {}
        CommandGroup(replacing: .appTermination) { item(.quit) }
        CommandGroup(after: .textEditing) {
            item(.find)
            item(.findNext)
            item(.findPrevious)
        }
        CommandGroup(after: .toolbar) {
            item(.toggleScheme)
            item(.cycleContrast)
            item(.nextAccent)
            item(.toggleGlass)
            item(.cycleDensity)
        }
        CommandGroup(before: .windowList) { item(.showWindow) }
        CommandMenu("Card") { CardCommands(model: model) }
        CommandMenu("Go") {
            item(.palette)
            Divider()
            item(.photos)
            item(.board)
            item(.reader)
            item(.theme)
            item(.due)
        }
        CommandMenu("Photo") {
            item(.openPhoto)
            item(.closePhoto)
            item(.previousPhoto)
            item(.nextPhoto)
            item(.actualSize)
            item(.photoInfo)
        }
        CommandMenu("Lab") { item(.runMeasurement) }
    }

    private func item(_ action: LabAction) -> ActionButton {
        ActionButton(model: model, action: action)
    }
}

/// The Card menu: every card action of the declaration, in its order.
private struct CardCommands: View {
    let model: AppModel

    var body: some View {
        ForEach(CardAction.allCases) { action in
            if let row = LabAction.of(action) {
                ActionButton(model: model, action: row)
            } else {
                Menu(action.title) {
                    ForEach(model.board.columns, id: \.id) { column in
                        Button(column.title) { model.moveSelectedCard(to: column.id) }
                            .disabled(!model.canMoveSelectedCard(to: column.id))
                    }
                }
            }
        }
    }
}
