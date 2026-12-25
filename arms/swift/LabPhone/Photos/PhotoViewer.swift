import LabCore
import LabKit
import SwiftUI

/// P2 to P4 and P6: the photos side by side, one to a page, over the filmstrip.
struct PhotoViewer: View {
    let model: PhoneModel
    let photos: PhotosModel
    let loader: ThumbnailLoader

    /// A zoomed photo takes the drag to pan, so the pages hold still.
    @State private var zoomed = false
    @State private var info: PhotoInfo.Item?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(photos.visible, id: \.id) { photo in
                        PhotoPage(
                            model: model, photo: photo, loader: loader, current: photo.id == photos.current,
                            zoomed: $zoomed
                        )
                        .containerRelativeFrame([.horizontal, .vertical])
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: position)
            .scrollIndicators(.hidden)
            .scrollDisabled(zoomed)
            Filmstrip(model: model, photos: photos, loader: loader)
                .clipShape(.rect(cornerRadius: BasaltTokens.radiusCard))
                .floatingSurface()
                .padding(.horizontal, 8)
        }
        .navigationTitle(photos.currentPhoto?.title ?? "Photo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Photo Info", systemImage: "info.circle") {
                model.react { info = photos.currentPhoto.map(PhotoInfo.Item.init) }
            }
        }
        .detailSheet(item: $info) { PhotoInfo(photo: $0.photo) }
        .onChange(of: photos.current) { zoomed = false }
    }

    private var position: Binding<String?> {
        Binding {
            photos.current
        } set: { id in
            guard let id, id != photos.current else { return }
            model.step(to: id) { photos.view(id) }
        }
    }
}

/// One photo, between fit and 1:1 by pinch and double tap.
private struct PhotoPage: View {
    let model: PhoneModel
    let photo: Photo
    let loader: ThumbnailLoader
    let current: Bool
    @Binding var zoomed: Bool

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    /// Points per image pixel; nil is fit.
    @State private var zoom: CGFloat?
    @State private var pan: CGSize = .zero
    @State private var area: CGSize = .zero
    @State private var pinchStart: CGFloat?
    @State private var panStart: CGSize?

    /// Points per image pixel that show the whole photo.
    private var fit: CGFloat {
        guard let image, area.width > 0, area.height > 0 else { return 1 }
        return min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
    }

    /// One image pixel on one display pixel.
    private var actual: CGFloat { 1 / displayScale }

    private var scale: CGFloat { zoom ?? fit }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                        .offset(pan)
                }
            }
            .clipped()
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                area = $0
            }
            .onTapGesture(count: 2) { model.react { toggleActualSize() } }
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        let start = pinchStart ?? scale
                        pinchStart = start
                        model.react { zoom(to: start * value.magnification) }
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            .gesture(
                DragGesture()
                    .onChanged { value in
                        let start = panStart ?? pan
                        panStart = start
                        let moved = CGSize(
                            width: start.width + value.translation.width,
                            height: start.height + value.translation.height)
                        model.react { pan = clamped(moved) }
                    }
                    .onEnded { _ in panStart = nil },
                isEnabled: zoom != nil && scale > fit
            )
            .task {
                let loaded = try? await loader.original(id: photo.id)
                guard !Task.isCancelled else { return }
                image = loaded
                if loaded != nil { model.photoShown(photo.id) }
            }
            // A photo left behind comes back at fit.
            .onChange(of: current) {
                if current, image != nil { model.photoShown(photo.id) }
                guard !current else { return }
                zoom = nil
                pan = .zero
            }
            .onChange(of: zoom) {
                if current { zoomed = zoom != nil && scale > fit }
            }
            .accessibilityElement()
            .accessibilityLabel(photo.title)
            .accessibilityAddTraits(.isImage)
    }

    /// Between fit and 1:1, whichever is larger: a small photo's 1:1 is below its fit.
    private func zoom(to value: CGFloat) {
        zoom = min(max(value, min(fit, actual)), max(fit, actual))
        pan = clamped(pan)
    }

    private func toggleActualSize() {
        zoom = zoom == actual ? nil : actual
        pan = .zero
    }

    /// A photo larger than the page pans up to its edges, a smaller one stays centred.
    private func clamped(_ offset: CGSize) -> CGSize {
        guard let image else { return .zero }
        let x = max(0, (CGFloat(image.width) * scale - area.width) / 2)
        let y = max(0, (CGFloat(image.height) * scale - area.height) / 2)
        return CGSize(width: min(max(offset.width, -x), x), height: min(max(offset.height, -y), y))
    }
}
