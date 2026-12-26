import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import LabCore
import OSLog
import Testing

/// Every method of the surface from Swift, on a dataset of five photos the test generates.
@Suite struct SurfaceTests {
    let lab: Lab
    var core: Core { lab.core }

    init() throws { lab = try Lab() }

    @Test func theCataloguePagesInManifestOrder() throws {
        #expect(try core.catalogueCount() == 5)
        let page = try core.cataloguePage(offset: 1, limit: 3)
        #expect(page.map(\.id) == ["p1", "p2", "p3"])
        #expect(try core.photo(id: "p1") == page[0])
        #expect(page[0].author == "Author 1")
        #expect(throws: CoreError.NotFound(message: "photo nope not found")) { try core.photo(id: "nope") }
    }

    @Test func aThumbnailIsAFileOfTheAskedSize() throws {
        let path = try core.thumbPath(id: "p2", pixelSize: 100)
        let source = try #require(CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect((image.width, image.height) == (100, 75))
        #expect(try core.thumbPath(id: "p2", pixelSize: 100) == path)
    }

    @Test func boardEditsUndoAndRedo() throws {
        let columns = try core.columns()
        #expect(columns.map(\.title) == ["Backlog", "Todo", "Doing", "Done"])
        let (from, to) = (columns[0].id, columns[2].id)
        let before = try core.cards(columnId: from)
        #expect(before.count == 200)
        let id = before[3].id

        try core.moveCard(id: id, toColumn: to, toPosition: 1)
        try core.renameCard(id: id, title: "Neu: 日本語")
        try core.setCardEstimate(id: id, estimate: 13)
        let moved = try core.cards(columnId: to)[1]
        #expect(moved.id == id && moved.title == "Neu: 日本語" && moved.estimate == 13)
        try core.setCardEstimate(id: id, estimate: nil)
        #expect(try core.cards(columnId: to)[1].estimate == nil)
        let copy = try core.duplicateCard(id: id)
        #expect(try core.cards(columnId: to)[2].id == copy)
        try core.deleteCard(id: id)
        let after = try core.cards(columnId: to)
        #expect(after.count == 201)

        for _ in 0..<6 { #expect(try core.undo()) }
        #expect(try !core.undo())
        #expect(try core.cards(columnId: from) == before)
        for _ in 0..<6 { #expect(try core.redo()) }
        #expect(try !core.redo())
        #expect(try core.cards(columnId: to) == after)
        #expect(throws: CoreError.InvalidEstimate(message: "estimate 14 is outside 0 to 13")) {
            try core.setCardEstimate(id: 1, estimate: 14)
        }
    }

    @Test func aDueDateCrossesTheSurface() throws {
        let column = try core.columns()[0].id
        #expect(try core.cards(columnId: column).allSatisfy { ($0.due != nil) == ($0.id % 5 == 0) })
        try core.setCardDue(id: 1, due: "2027-01-05")
        #expect(try core.cards(columnId: column)[0].due == "2027-01-05")
        try core.setCardDue(id: 1, due: nil)
        #expect(try core.cards(columnId: column)[0].due == nil)
        #expect(try core.undo())
        #expect(try core.cards(columnId: column)[0].due == "2027-01-05")
        #expect(throws: CoreError.InvalidDue(message: #"due date "tomorrow" is not a calendar day (YYYY-MM-DD)"#)) {
            try core.setCardDue(id: 1, due: "tomorrow")
        }
    }

    @Test func theReaderListsChaptersAndPoints() throws {
        #expect(try core.readerChapters().map(\.title) == ["One", "Two"])
        #expect(try core.readerChapter(index: 1).text == "# Two\n\nmore\n")
        #expect(try core.readerSeries() == [SeriesPoint(date: "2026-01-01", value: 1.5), SeriesPoint(date: "2026-01-02", value: 2)])
    }

    @Test func controlsActOnlyWhileTheyAreOn() {
        #expect(!core.stallTick() && !core.inputDelay())
        core.setControl(control: .stall)
        #expect((0..<60).filter { _ in core.stallTick() }.count == 1)
        core.setControl(control: .inputDelay)
        #expect(ContinuousClock().measure { _ = core.inputDelay() } >= .milliseconds(50))
        core.setControl(control: .ballast)
        #expect(!core.stallTick() && !core.inputDelay())
        core.setControl(control: nil)
        #expect(!core.stallTick())
    }

    /// The names and the subsystem are the port's contract with the drivers (PROTOCOL.md section 4).
    @Test func theSignpostsReachTheLogStore() async throws {
        // A position at the post itself skips it: read from a little earlier, the pid keeps other runs out.
        let start = Date.now.addingTimeInterval(-5)
        core.signpostReady(screen: .board)
        core.signpostPresented()
        // The system's store: the one of the current process holds no signposts. It answers after 1 to 2 s, and now and then
        // a read comes back empty, hence the retries.
        let store = try OSLogStore(scope: .system)
        let ours = NSPredicate(format: "subsystem == 'com.jkrumm.basaltlab' AND processIdentifier == %d", getpid())
        var seen: [String: String] = [:]
        for _ in 0..<10 where seen.count < 2 {
            try await Task.sleep(for: .seconds(1))
            for case let post as OSLogEntrySignpost in try store.getEntries(at: store.position(date: start), matching: ours) {
                seen[post.signpostName] = post.composedMessage
            }
        }
        #expect(seen["lab.ready"] == "board")
        #expect(seen["lab.presented"] != nil)
    }
}

/// A core on a fresh directory, removed with the test.
final class Lab: Sendable {
    let core: Core
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "lab-ffi-\(UUID().uuidString)")
        let dataset = root.appending(path: "dataset")
        try Self.write(dataset)
        core = try Core.open(
            dbPath: root.appending(path: "data/lab.db").path,
            datasetDir: dataset.path,
            cacheDir: root.appending(path: "cache").path)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private static func write(_ dataset: URL) throws {
        let images = dataset.appending(path: "images"), chapters = dataset.appending(path: "reader/chapters")
        for dir in [images, chapters] { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        let rows: [[String: Any]] = try (0..<5).map { i in
            let bytes = try jpeg(shade: Double(i) / 5)
            try bytes.write(to: images.appending(path: "p\(i).jpg"))
            return [
                "id": "p\(i)", "url": "https://example.com/p\(i).jpg", "bytes": bytes.count,
                "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
                "author": "Author \(i)", "authorUrl": "https://example.com/a", "landingUrl": "https://example.com/l",
                "licence": "https://example.com/by", "title": "Photo \(i)",
            ]
        }
        try JSONSerialization.data(withJSONObject: ["count": 5, "totalBytes": 0, "images": rows])
            .write(to: dataset.appending(path: "manifest.json"))
        try Data("# One\n\nfirst words\n".utf8).write(to: chapters.appending(path: "ch01.md"))
        try Data("# Two\n\nmore\n".utf8).write(to: chapters.appending(path: "ch02.md"))
        try Data("date,value\n2026-01-01,1.5\n2026-01-02,2\n".utf8).write(to: dataset.appending(path: "reader/series.csv"))
    }

    private static func jpeg(shade: Double) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: shade, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
