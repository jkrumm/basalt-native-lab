import LabKit
import SwiftUI

/// The one action table (SH4): every action has its menu, its title and its shortcut here, and nowhere else.
enum LabAction: String, CaseIterable, Identifiable {
    case photos, board, reader, theme, openPhoto, closePhoto, previousPhoto, nextPhoto, actualSize, photoInfo, find,
        findNext, findPrevious, toggleScheme, cycleContrast, nextAccent,
        toggleGlass, cycleDensity, showWindow, runMeasurement, quit
    case palette, editCard, editEstimate, sortByEstimate, duplicateCard, deleteCard, moveCardUp, moveCardDown,
        moveCardLeft, moveCardRight

    var id: String { rawValue }

    /// The actions of the Photos screen, off while another one shows.
    var isForPhotos: Bool {
        [.openPhoto, .closePhoto, .previousPhoto, .nextPhoto, .actualSize, .photoInfo].contains(self)
    }

    var title: String {
        switch self {
        case .photos: LabScreen.photos.title
        case .board: LabScreen.board.title
        case .reader: LabScreen.reader.title
        case .theme: LabScreen.theme.title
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
        case .editCard: "Edit Card Title"
        case .editEstimate: "Edit Estimate"
        case .sortByEstimate: "Sort by Estimate"
        case .duplicateCard: "Duplicate Card"
        case .deleteCard: "Delete Card"
        case .moveCardUp: "Move Card Up"
        case .moveCardDown: "Move Card Down"
        case .moveCardLeft: "Move Card Left"
        case .moveCardRight: "Move Card Right"
        }
    }

    /// Whether the action needs a selected card.
    var actsOnCard: Bool {
        switch self {
        case .editCard, .editEstimate, .sortByEstimate, .duplicateCard, .deleteCard, .moveCardUp, .moveCardDown,
            .moveCardLeft, .moveCardRight:
            true
        default: false
        }
    }

    var key: Character {
        switch self {
        case .photos: "1"
        case .board: "2"
        case .reader: "3"
        case .theme: "4"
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
        case .editCard: KeyEquivalent.return.character
        case .editEstimate, .sortByEstimate: "e"
        case .duplicateCard: "d"
        case .deleteCard: KeyEquivalent.delete.character
        case .moveCardUp: KeyEquivalent.upArrow.character
        case .moveCardDown: KeyEquivalent.downArrow.character
        case .moveCardLeft: KeyEquivalent.leftArrow.character
        case .moveCardRight: KeyEquivalent.rightArrow.character
        }
    }

    var modifiers: EventModifiers {
        switch self {
        case .toggleScheme, .toggleGlass: [.command, .option]
        case .findPrevious, .cycleContrast, .nextAccent, .cycleDensity, .runMeasurement, .sortByEstimate:
            [.command, .shift]
        case .moveCardUp, .moveCardDown, .moveCardLeft, .moveCardRight: [.command, .option]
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
        CommandMenu("Card") {
            item(.editCard)
            item(.editEstimate)
            item(.sortByEstimate)
            item(.duplicateCard)
            item(.deleteCard)
            Divider()
            item(.moveCardUp)
            item(.moveCardDown)
            item(.moveCardLeft)
            item(.moveCardRight)
        }
        CommandMenu("Go") {
            item(.palette)
            Divider()
            item(.photos)
            item(.board)
            item(.reader)
            item(.theme)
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
