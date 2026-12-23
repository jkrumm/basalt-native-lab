import AppKit
import LabKit
import SwiftUI

/// P1 to P6: the grid of the whole catalogue, the viewer over it and the info panel beside them.
struct PhotosView: View {
    let model: AppModel

    /// `lab.ready` waits for this many thumbnails on screen.
    private static let readyCount = 20
    private nonisolated static let cellMinimum: CGFloat = 140
    private nonisolated static let spacing: CGFloat = 4
    private nonisolated static let inset: CGFloat = 8

    @State private var shown: Set<String> = []
    @State private var signalled = false
    @State private var columns = 1
    @FocusState private var focused: Bool
    /// SH7: the grid cell and the viewer's stage share one frame, so the photo moves between them.
    @Namespace private var viewer

    private var photos: PhotosModel { model.photos }

    var body: some View {
        @Bindable var photos = model.photos
        ZStack {
            if let failure = photos.failure {
                ContentUnavailableView(
                    "Can’t Read the Photos", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else if let loader = photos.loader {
                grid(loader)
                    .accessibilityHidden(photos.viewing)
                if photos.viewing {
                    PhotoViewer(model: model, loader: loader, viewer: viewer)
                        .background(.background)
                }
            }
        }
        .animation(Motion.selection, value: photos.viewing)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .return, .escape], action: press)
        .inspector(isPresented: $photos.showsInfo) {
            PhotoInfo(photo: photos.currentPhoto)
                .inspectorColumnWidth(min: 220, ideal: 260, max: 340)
        }
        .toolbar {
            if photos.viewing {
                ToolbarItem(placement: .navigation) {
                    Button(LabAction.closePhoto.title, systemImage: "chevron.backward") {
                        model.perform(.closePhoto)
                    }
                    .help(LabAction.closePhoto.title)
                }
            }
            ToolbarItem {
                Button(LabAction.photoInfo.title, systemImage: "info.circle") { model.perform(.photoInfo) }
                    .help(LabAction.photoInfo.title)
            }
        }
        .onChange(of: model.searchText) { model.react { photos.filter(model.searchText) } }
        .task {
            guard let core = model.library?.core else { return }
            await photos.load(core: core)
            photos.filter(model.searchText)
            focused = true
            // Nothing to wait for: an empty grid is its content.
            if photos.loaded && photos.visible.isEmpty { signal() }
        }
    }

    private func grid(_ loader: ThumbnailLoader) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: Self.cellMinimum), spacing: Self.spacing)],
                    spacing: Self.spacing
                ) {
                    ForEach(photos.visible, id: \.id) { photo in
                        PhotoCell(photo: photo, loader: loader, selected: photos.selection.contains(photo.id)) {
                            cellShown(photo.id)
                        }
                        .matchedGeometryEffect(id: photo.id, in: viewer, isSource: !photos.viewing)
                        .onTapGesture { tap(photo.id) }
                    }
                }
                .padding(Self.inset)
            }
            .onGeometryChange(for: Int.self) {
                // The count an adaptive `GridItem` arrives at, for the up and down keys.
                max(1, Int(($0.size.width - 2 * Self.inset + Self.spacing) / (Self.cellMinimum + Self.spacing)))
            } action: {
                columns = $0
            }
            .onChange(of: photos.current) {
                if let current = photos.current { proxy.scrollTo(current) }
            }
        }
    }

    /// One handler for one and two clicks, so a single click does not wait out the double-click interval.
    private func tap(_ id: String) {
        focused = true
        let double = NSApp.currentEvent?.clickCount == 2
        model.react {
            if double {
                photos.open(id)
            } else {
                photos.click(id, modifiers: NSEvent.modifierFlags)
            }
        }
    }

    private func press(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .leftArrow: model.perform(.previousPhoto)
        case .rightArrow: model.perform(.nextPhoto)
        case .upArrow where !photos.viewing: model.react { photos.step(-columns) }
        case .downArrow where !photos.viewing: model.react { photos.step(columns) }
        case .return where !photos.viewing: model.perform(.openPhoto)
        case .escape where photos.viewing: model.perform(.closePhoto)
        default: return .ignored
        }
        return .handled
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
