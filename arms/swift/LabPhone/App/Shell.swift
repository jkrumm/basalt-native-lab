import LabKit
import SwiftUI

/// SH1 and SH2: the tab bar of the four screens, each with its navigation bar, search field and scheme toggle.
struct Shell: View {
    @Bindable var model: PhoneModel

    var body: some View {
        TabView(selection: selection) {
            ForEach(LabScreen.allCases) { screen in
                Tab(screen.title, systemImage: screen.symbol, value: screen) {
                    NavigationStack {
                        ScreenPage(model: model, screen: screen)
                    }
                }
            }
        }
        .preferredColorScheme(model.scheme)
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
            .searchable(text: $model.searchText, placement: .navigationBarDrawer(displayMode: .always))
            .toolbar {
                Button("Toggle Color Scheme", systemImage: "circle.lefthalf.filled") {
                    model.toggleScheme(from: colorScheme)
                }
            }
            .onAppear { model.screenAppeared(screen) }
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
                case .photos: PhotosScreen()
                case .board: BoardScreen()
                case .reader: ReaderScreen()
                case .theme: ThemeScreen()
                }
            }
        #endif
    }
}
