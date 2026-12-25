import Foundation

/// The core's thumbnail call on a concurrent queue: a miss decodes, which may run neither on the main thread nor on the
/// JavaScript thread (spec/comparability.md). The React Native package binds the core for JavaScript alone, so this opens
/// its own handle on the same database and thumbnail cache, through the Swift bindings of the same library
/// (core-bindings.sh). How many calls are in flight is JavaScript's choice (photos/thumbs.ts).
final class Thumbs: @unchecked Sendable {
    static let shared = Thumbs()

    let queue = DispatchQueue(label: "com.jkrumm.basaltlab.thumbs", qos: .userInitiated, attributes: .concurrent)
    private let lock = NSLock()
    private var paths: [String: String] = [:]
    private var core: Core?

    func use(_ paths: [String: String]) {
        lock.withLock { self.paths = paths }
    }

    func path(id: String, pixelSize: Int) throws -> String {
        try open().thumbPath(id: id, pixelSize: UInt32(pixelSize))
    }

    /// Opened on the first thumbnail: JavaScript has seeded the database by then.
    private func open() throws -> Core {
        try lock.withLock {
            if let core { return core }
            let opened = try Core.open(
                dbPath: paths["database", default: ""], datasetDir: paths["dataset", default: ""],
                cacheDir: paths["thumbs", default: ""])
            core = opened
            return opened
        }
    }
}
