import AppKit
import LabCore
import Testing
import UniformTypeIdentifiers

@testable import LabMac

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

    @Test func shiftSelectsARangeAndCommandToggles() {
        let photos = PhotosModel()
        photos.show((0..<6).map { photo("p\($0)", title: "T\($0)") })
        photos.click("p1", modifiers: [])
        photos.click("p3", modifiers: .shift)
        #expect(photos.selection == ["p1", "p2", "p3"])
        photos.click("p2", modifiers: .command)
        photos.click("p5", modifiers: .command)
        #expect(photos.selection == ["p1", "p3", "p5"])
        photos.step(1)
        #expect(photos.selection == ["p5"])
        photos.filter("T0")
        #expect(photos.visible.map(\.id) == ["p0"])
        #expect(photos.selection.isEmpty && photos.current == nil)
    }

    private func photo(_ id: String, title: String) -> Photo {
        Photo(
            id: id, url: "", sha256: "", bytes: 0, author: "A", authorUrl: "", landingUrl: "", licence: "",
            title: title)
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
