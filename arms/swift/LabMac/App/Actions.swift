import LabKit
import SwiftUI

/// The one action table (SH4): every action has its menu, its title and its shortcut here, and nowhere else.
enum LabAction: String, CaseIterable, Identifiable {
    case photos, board, reader, theme, find, findNext, findPrevious, toggleScheme, cycleContrast, nextAccent,
        toggleGlass,
        cycleDensity, showWindow, runMeasurement, quit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .photos: LabScreen.photos.title
        case .board: LabScreen.board.title
        case .reader: LabScreen.reader.title
        case .theme: LabScreen.theme.title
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
        }
    }

    var key: Character {
        switch self {
        case .photos: "1"
        case .board: "2"
        case .reader: "3"
        case .theme: "4"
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
        }
    }

    var modifiers: EventModifiers {
        switch self {
        case .toggleScheme: [.command, .option]
        case .toggleGlass: [.command, .option]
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
        CommandMenu("Go") {
            item(.photos)
            item(.board)
            item(.reader)
            item(.theme)
        }
        CommandMenu("Lab") { item(.runMeasurement) }
    }

    private func item(_ action: LabAction) -> ActionButton {
        ActionButton(model: model, action: action)
    }
}
