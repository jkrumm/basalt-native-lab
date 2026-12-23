import LabKit
import SwiftUI

/// P1 to P6: the grid of the whole catalogue, with the viewer pushed on the tab's stack.
struct PhotosView: View {
    let model: PhoneModel

    /// `lab.ready` waits for this many thumbnails on screen.
    private static let readyCount = 20
    private static let cellMinimum: CGFloat = 96
    private static let spacing: CGFloat = 2

    @State private var photos = PhotosModel()
    @State private var shown: Set<String> = []
    @State private var signalled = false

    var body: some View {
        ZStack {
            if let failure = photos.failure {
                ContentUnavailableView(
                    "Can’t Read the Photos", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else if let loader = photos.loader {
                grid(loader)
            }
        }
        .navigationDestination(isPresented: $photos.viewing) {
            if let loader = photos.loader {
                PhotoViewer(model: model, photos: photos, loader: loader)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(photos.selecting ? "Done" : "Select") { model.react { photos.toggleSelecting() } }
            }
        }
        .onChange(of: model.searchText) { model.react { photos.filter(model.searchText) } }
        // Back on the tab the thumbnails load again, so `lab.ready` follows them again; a pop from the viewer does not.
        .onDisappear {
            guard !photos.viewing else { return }
            signalled = false
            shown = []
        }
        .task {
            guard let core = model.library?.core else { return }
            await photos.load(core: core)
            photos.filter(model.searchText)
            // Nothing to wait for: an empty grid is its content.
            if photos.loaded && photos.visible.isEmpty { signal() }
        }
    }

    private func grid(_ loader: ThumbnailLoader) -> some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: Self.cellMinimum), spacing: Self.spacing)],
                spacing: Self.spacing
            ) {
                ForEach(photos.visible, id: \.id) { photo in
                    PhotoCell(photo: photo, loader: loader, selected: photos.selection.contains(photo.id)) {
                        cellShown(photo.id)
                    }
                    .onTapGesture { model.react { photos.tap(photo.id) } }
                }
            }
        }
    }

    private func cellShown(_ id: String) {
        guard !signalled else { return }
        shown.insert(id)
        if shown.count >= min(Self.readyCount, photos.visible.count) { signal() }
    }

    private func signal() {
        guard !signalled else { return }
        signalled = true
        shown = []
        model.screenAppeared(.photos)
    }
}
