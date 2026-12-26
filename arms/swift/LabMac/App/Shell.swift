import AppKit
import LabKit
import SwiftUI

/// SH1 and SH2: the sidebar of the screens, the toolbar's search field and scheme toggle.
struct Shell: View {
    @Bindable var model: AppModel
    @FocusState private var searching: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            List(LabScreen.sidebar, selection: selection) { screen in
                Label(screen.title, systemImage: screen.symbol)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 220, max: 220)
            .toolbar(removing: .sidebarToggle)
            .background(FixedSidebar())
            .modifier(SidebarMaterial())
        } detail: {
            detail
                .navigationTitle(model.screen.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Inside the identity of the screen, so each appearance signposts `lab.ready`. Photos signposts
                // its own, when its thumbnails show.
                .onAppear {
                    #if HELLO
                        model.screenAppeared(model.screen)
                    #else
                        if model.screen != .photos { model.screenAppeared(model.screen) }
                    #endif
                }
                .id(model.screen)
        }
        .animation(Motion.selection, value: model.screen)
        .searchable(text: $model.searchText, placement: .toolbar)
        .searchFocused($searching)
        // The Reader has a find bar of its own.
        .onChange(of: model.searchRequests) { searching = model.screen != .reader }
        .onChange(of: searching) { model.searching = searching }
        .toolbar {
            ToolbarItem {
                Button(LabAction.toggleScheme.title, systemImage: "circle.lefthalf.filled") {
                    model.perform(.toggleScheme)
                }
                .help(LabAction.toggleScheme.title)
            }
            // T4: solid glass drops the item's own glass capsule.
            .sharedBackgroundVisibility(model.theme.glass == .solid ? .hidden : .automatic)
        }
        .background(WindowSetup(clock: model.clock))
        .onAppear { model.openMainWindow = { openWindow(id: "main") } }
        .themed(model.theme)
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
                case .photos: PhotosView(model: model)
                case .board: BoardView(model: model)
                case .reader: ReaderView(model: model)
                case .theme: ThemeView(model: model)
                case .due: DueView(model: model)
                }
            }
        #endif
    }
}
