import Foundation

/// Where an arm's data lives: `<home>/arms/<arm>`, the home being `BASALT_LAB_HOME`, else `~/BasaltLab`, as for every arm.
public struct LabPaths: Sendable, Equatable {
    public let home: URL
    public let data: URL
    public let database: URL
    public let thumbnails: URL
    /// What `Core.open` takes: `manifest.json`, `images/` and `reader/`, assembled from links by `assembleDataset`.
    public let dataset: URL
    public let images: URL

    public init(arm: String, environment: [String: String] = ProcessInfo.processInfo.environment) {
        func directory(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }
        home =
            environment["BASALT_LAB_HOME"].map(directory)
            ?? directory(NSHomeDirectory()).appending(path: "BasaltLab", directoryHint: .isDirectory)
        data = home.appending(path: "arms/\(arm)", directoryHint: .isDirectory)
        database = environment["LAB_DB"].map { URL(fileURLWithPath: $0) } ?? data.appending(path: "lab.db")
        thumbnails = data.appending(path: "thumbs", directoryHint: .isDirectory)
        dataset = data.appending(path: "dataset", directoryHint: .isDirectory)
        images =
            environment["LAB_DATASET_DIR"].map(directory)
            ?? home.appending(path: "dataset/images", directoryHint: .isDirectory)
    }

    /// `--lab-reset`: removes the database, its WAL files and the thumbnail cache.
    public func wipe() throws {
        let files = FileManager.default
        for path in ["", "-wal", "-shm"].map({ database.path + $0 }) + [thumbnails.path]
        where files.fileExists(atPath: path) {
            try files.removeItem(atPath: path)
        }
    }

    /// Links the shipped manifest and reader corpus and the image files into `dataset`.
    public func assembleDataset(manifest: URL, reader: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: dataset, withIntermediateDirectories: true)
        for (name, target) in [("manifest.json", manifest), ("reader", reader), ("images", images)] {
            let link = dataset.appending(path: name).path
            try? files.removeItem(atPath: link)
            try files.createSymbolicLink(atPath: link, withDestinationPath: target.path)
        }
    }
}
