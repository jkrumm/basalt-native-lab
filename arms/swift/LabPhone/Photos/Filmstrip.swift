import SwiftUI

/// P3: every photo in a row under the viewer. A drag scrubs through them, and the row follows the current one.
struct Filmstrip: View {
    let model: PhoneModel
    let photos: PhotosModel
    let loader: ThumbnailLoader

    private static let side: CGFloat = 48
    private static let spacing: CGFloat = 4

    /// The position the drag started at.
    @State private var scrubStart: Int?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Self.spacing) {
                    ForEach(photos.visible, id: \.id) { photo in
                        PhotoCell(photo: photo, loader: loader, selected: false)
                            .frame(width: Self.side, height: Self.side)
                            .overlay {
                                if photo.id == photos.current {
                                    RoundedRectangle(cornerRadius: 6).strokeBorder(.tint, lineWidth: 3)
                                }
                            }
                            .onTapGesture {
                                guard photo.id != photos.current else { return }
                                model.step(to: photo.id) { photos.view(photo.id) }
                            }
                    }
                }
                .padding(Self.spacing * 2)
                .animation(Motion.selection, value: photos.current)
            }
            // The drag scrubs, so the row never scrolls on its own: it only follows the current photo.
            .scrollDisabled(true)
            .scrollIndicators(.hidden)
            .frame(height: Self.side + Self.spacing * 4)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        guard let start = scrubStart ?? photos.position(of: photos.current) else { return }
                        scrubStart = start
                        // Dragging left pulls later photos in.
                        let moved = Int(value.translation.width / (Self.side + Self.spacing))
                        let target = min(max(start - moved, 0), photos.visible.count - 1)
                        let id = photos.visible[target].id
                        if id != photos.current { model.step(to: id) { photos.view(id) } }
                    }
                    .onEnded { _ in scrubStart = nil }
            )
            .onAppear { follow(proxy) }
            .onChange(of: photos.current) { follow(proxy) }
        }
    }

    private func follow(_ proxy: ScrollViewProxy) {
        // Unwrapped: an optional id matches no row.
        if let current = photos.current { proxy.scrollTo(current, anchor: .center) }
    }
}
