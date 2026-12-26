import LabKit
import SwiftUI

/// SH1 and SH2: the tab bar of the screens, each with its navigation bar, search field and scheme toggle.
struct Shell: View {
    @Bindable var model: PhoneModel

    var body: some View {
        TabView(selection: selection) {
            ForEach(LabScreen.sidebar) { screen in
                Tab(screen.title, systemImage: screen.symbol, value: screen) {
                    NavigationStack {
                        ScreenPage(model: model, screen: screen)
                    }
                }
            }
        }
        .animation(Motion.selection, value: model.screen)
        .themed(model.theme)
    }

    private var selection: Binding<LabScreen> {
        Binding {
            model.screen
        } set: { screen in
            guard screen != model.screen else { return }
            model.react { model.screen = screen }
        }
    }
}

private struct ScreenPage: View {
    @Bindable var model: PhoneModel
    let screen: LabScreen
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(screen.title)
            .barMaterial()
            .searchable(text: $model.searchText, placement: .navigationBarDrawer(displayMode: .always))
            .toolbar {
                Button("Toggle Color Scheme", systemImage: "circle.lefthalf.filled") {
                    model.toggleScheme(from: colorScheme)
                }
            }
            .onAppear {
                // Photos signals its own `lab.ready`, once its thumbnails show; the hello twin has none.
                if screen != .photos || isHello { model.screenAppeared(screen) }
            }
    }

    private var isHello: Bool {
        #if HELLO
            true
        #else
            false
        #endif
    }

    @ViewBuilder private var content: some View {
        #if HELLO
            Color.clear
        #else
            if let failure = model.failure {
                ContentUnavailableView(
                    "Can’t Open the Lab", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else {
                switch screen {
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
