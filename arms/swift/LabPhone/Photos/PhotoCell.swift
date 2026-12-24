import LabCore
import SwiftUI

/// One square thumbnail. Its load starts when it comes on screen and is cancelled when it leaves.
struct PhotoCell: View {
    let photo: Photo
    let loader: ThumbnailLoader
    let selected: Bool
    var shown: () -> Void = {}

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var side: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: displayScale).resizable().scaledToFill()
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.tint, lineWidth: 3)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .tint)
                        .padding(4)
                }
            }
            .animation(Motion.selection, value: selected)
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                side = $0
            }
            .task(id: side) {
                guard side > 0,
                    let loaded = try? await loader.image(id: photo.id, points: side, scale: displayScale)
                else { return }
                image = loaded
                shown()
            }
            .onDisappear { image = nil }
            .accessibilityElement()
            .accessibilityLabel("\(photo.title), by \(photo.author)")
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}
