import AppKit
import LabKit
import SwiftUI

/// SH1 and SH2: the sidebar of the four screens, the toolbar's search field and scheme toggle.
struct Shell: View {
    @Bindable var model: AppModel
    @FocusState private var searching: Bool

    var body: some View {
        NavigationSplitView {
            List(LabScreen.allCases, selection: selection) { screen in
                Label(screen.title, systemImage: screen.symbol)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 220, max: 220)
            .toolbar(removing: .sidebarToggle)
            .background(FixedSidebar())
        } detail: {
            detail
                .navigationTitle(model.screen.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Inside the identity of the screen, so each appearance signposts `lab.ready`.
                .onAppear { model.screenAppeared(model.screen) }
                .id(model.screen)
        }
        .searchable(text: $model.searchText, placement: .toolbar)
        .searchFocused($searching)
        .onChange(of: model.searchRequests) { searching = true }
        .toolbar {
            ToolbarItem {
                Button(LabAction.toggleScheme.title, systemImage: "circle.lefthalf.filled") {
                    model.perform(.toggleScheme)
                }
                .help(LabAction.toggleScheme.title)
            }
        }
        .background(WindowSetup(clock: model.clock))
    }

    private var selection: Binding<LabScreen?> {
        Binding {
            model.screen
        } set: { screen in
            guard let screen, screen != model.screen else { return }
            model.react { model.screen = screen }
        }
    }

    @ViewBuilder private var detail: some View {
        #if HELLO
            Color.clear
        #else
            if let failure = model.failure {
                ContentUnavailableView(
                    "Can’t Open the Lab", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else {
                switch model.screen {
                case .photos: PhotosScreen()
                case .board: BoardScreen()
                case .reader: ReaderScreen()
                case .theme: ThemeScreen()
                }
            }
        #endif
    }
}
