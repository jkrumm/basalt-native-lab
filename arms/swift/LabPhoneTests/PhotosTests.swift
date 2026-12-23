import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import LabPhone

/// The sizes a loader asked its source for.
private nonisolated final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UInt32] = []

    func add(_ value: UInt32) { lock.withLock { values.append(value) } }
    var sizes: [UInt32] { lock.withLock { values } }
}

@MainActor
struct PhotosTests {
    @Test func thumbnailLoaderAsksPixelSize() async throws {
        let file = try onePixelImage()
        defer { try? FileManager.default.removeItem(at: file) }
        let asked = Asked()
        let loader = ThumbnailLoader { _, size in
            asked.add(size)
            return file.path
        }
        _ = try await loader.image(id: "a", points: 150, scale: 2)
        _ = try await loader.image(id: "a", points: 140.25, scale: 2)
        #expect(asked.sizes == [300, 281])
    }

    @Test func thumbnailLoaderCancelsOffScreen() async {
        let asked = Asked()
        let loader = ThumbnailLoader { _, size in
            asked.add(size)
            return "/nowhere"
        }
        // The task starts only once this one suspends, so it is cancelled before it runs, as a cell's is.
        let load = Task { try await loader.image(id: "a", points: 150, scale: 2) }
        load.cancel()
        await #expect(throws: CancellationError.self) { try await load.value }
        #expect(asked.sizes == [])
    }

    private func onePixelImage() throws -> URL {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        let context = try #require(
            CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return file
    }
}
