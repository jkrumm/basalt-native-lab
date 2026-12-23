import Foundation
import ImageIO
import LabCore

/// Asks the core for thumbnail files and decodes them off the main thread. A cell's task is cancelled when the cell
/// leaves the screen, and a cancelled load neither asks the core nor decodes.
actor ThumbnailLoader {
    typealias Source = @Sendable (_ id: String, _ pixelSize: UInt32) throws -> String

    /// Above every photo's long edge: the core never upscales, so this is the photo at its own pixels.
    static let originalSize: UInt32 = 16_384

    private let source: Source

    init(source: @escaping Source) {
        self.source = source
    }

    init(core: Core) {
        source = { try core.thumbPath(id: $0, pixelSize: $1) }
    }

    /// The thumbnail that fills `points` at the display's backing `scale`.
    func image(id: String, points: CGFloat, scale: CGFloat) async throws -> CGImage {
        try await Self.load(source, id, UInt32((points * scale).rounded(.up)))
    }

    /// The photo at 1:1.
    func original(id: String) async throws -> CGImage {
        try await Self.load(source, id, Self.originalSize)
    }

    /// Off the actor, so one decode never waits for another.
    @concurrent private static func load(_ source: Source, _ id: String, _ pixelSize: UInt32) async throws -> CGImage {
        try Task.checkCancellation()
        let url = URL(fileURLWithPath: try source(id, pixelSize))
        try Task.checkCancellation()
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let file = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(file, 0, options)
        else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url]) }
        return image
    }
}
