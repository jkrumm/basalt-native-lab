import AppKit
import LabKit
import SwiftUI

/// P2 to P4: the photo, zoomed by pinch, scroll and double-click between fit and 1:1, over its filmstrip.
struct PhotoViewer: View {
    let model: AppModel
    let loader: ThumbnailLoader
    /// SH7: the namespace the grid cells share with the stage.
    let viewer: Namespace.ID

    @Environment(\.displayScale) private var displayScale
    @Environment(\.labTheme) private var theme
    @State private var image: CGImage?
    /// Points per image pixel; nil is fit.
    @State private var zoom: CGFloat?
    @State private var pan: CGSize = .zero
    @State private var area: CGSize = .zero
    @State private var pinchStart: CGFloat?
    @State private var panStart: CGSize?
    @State private var hovering = false
    @State private var scrollMonitor: Any?

    private var photos: PhotosModel { model.photos }

    /// Points per image pixel that show the whole photo.
    private var fit: CGFloat {
        guard let image, area.width > 0, area.height > 0 else { return 1 }
        return min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
    }

    /// One image pixel on one display pixel.
    private var actual: CGFloat { 1 / displayScale }

    private var scale: CGFloat { zoom ?? fit }

    var body: some View {
        VStack(spacing: 0) {
            stage
                .overlay(alignment: .bottomTrailing) { zoomControl }
            // SH8: the filmstrip floats over the canvas in the glass container.
            GlassEffectContainer {
                Filmstrip(model: model, loader: loader)
                    .floatingSurface()
            }
            .padding(theme.spacing)
        }
        .task(id: photos.current) {
            guard let id = photos.current else { return }
            let loaded = try? await loader.original(id: id)
            // The viewer moved on while this one decoded.
            guard !Task.isCancelled else { return }
            // A photo that fails to load leaves the stage empty, never the one before it under this title.
            image = loaded
            zoom = nil
            pan = .zero
            if loaded != nil { model.photoShown(id) }
        }
        .onChange(of: photos.actualSizeRequests) { toggleActualSize() }
    }

    private var stage: some View {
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
            .matchedGeometryEffect(id: photos.current ?? "", in: viewer)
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
                    .onEnded { _ in panStart = nil }
            )
            .onHover { hovering = $0 }
            // SwiftUI has no scroll-wheel modifier on the Mac.
            .onAppear {
                scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                    guard hovering else { return event }
                    model.react { zoom(to: scale * exp(event.scrollingDeltaY * 0.005)) }
                    return nil
                }
            }
            .onDisappear {
                if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
                scrollMonitor = nil
            }
            .accessibilityElement()
            .accessibilityLabel(photos.currentPhoto?.title ?? "Photo")
            .accessibilityAddTraits(.isImage)
    }

    /// SH8: the zoom control, a floating glass button beside the filmstrip's surface.
    private var zoomControl: some View {
        GlassEffectContainer {
            Button {
                model.perform(.actualSize)
            } label: {
                Text(zoom == actual ? "Fit" : "1:1")
                    .monospacedDigit()
                    .padding(theme.spacing)
                    .frame(minWidth: 24, minHeight: 24)
                    .floatingSurface()
                    // A plain button is the size of its text to VoiceOver unless the shape says otherwise.
                    .contentShape([.interaction, .accessibility], Rectangle())
            }
            .buttonStyle(.plain)
            .help(LabAction.actualSize.title)
        }
        .padding(theme.spacing)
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

    /// A photo larger than the stage pans up to its edges, a smaller one stays centred.
    private func clamped(_ offset: CGSize) -> CGSize {
        guard let image else { return .zero }
        let x = max(0, (CGFloat(image.width) * scale - area.width) / 2)
        let y = max(0, (CGFloat(image.height) * scale - area.height) / 2)
        return CGSize(width: min(max(offset.width, -x), x), height: min(max(offset.height, -y), y))
    }
}
