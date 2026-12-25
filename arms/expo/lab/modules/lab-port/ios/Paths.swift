import Foundation
import SDWebImage

/// The App Group the iPhone arms share the photos through; `make dataset-phone` fills `<group>/Library/dataset`.
private let datasetGroup = "group.com.jkrumm.basaltlab"

/// The arm's data under Application Support, the images in the shared group. `BASALT_LAB_HOME`, `LAB_DB`,
/// `LAB_DATASET_DIR` and `LAB_MANIFEST` override, which a simulator run uses.
enum Paths {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func prepare(
        reset: Bool, environment: [String: String] = ProcessInfo.processInfo.environment, bundle: Bundle = .main
    ) throws -> [String: String] {
        let files = FileManager.default
        let home =
            environment["BASALT_LAB_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL.applicationSupportDirectory.appending(path: "BasaltLab", directoryHint: .isDirectory)
        let data = home.appending(path: "arms/expo-ios", directoryHint: .isDirectory)
        let database = environment["LAB_DB"] ?? data.appending(path: "lab.db").path
        let thumbs = data.appending(path: "thumbs").path
        let dataset = data.appending(path: "dataset")
        let group = files.containerURL(forSecurityApplicationGroupIdentifier: datasetGroup)
        guard
            let images = environment["LAB_DATASET_DIR"]
                ?? group?.appending(path: "Library/dataset/images").path
        else {
            throw Failure(description: "no App Group \(datasetGroup) and no LAB_DATASET_DIR")
        }
        guard let resources = bundle.resourcePath else { throw Failure(description: "no bundle resources") }

        if reset {
            // The image library keeps a disk cache of its own (expo-image over SDWebImage).
            let caches = [thumbs, SDImageCache.shared.diskCachePath]
            for path in ["", "-wal", "-shm"].map({ database + $0 }) + caches where files.fileExists(atPath: path) {
                try files.removeItem(atPath: path)
            }
        }
        try files.createDirectory(at: dataset, withIntermediateDirectories: true)
        let links = [
            ("manifest.json", environment["LAB_MANIFEST"] ?? resources + "/manifest.json"),
            ("reader", resources + "/reader"),
            ("images", images),
        ]
        for (name, target) in links {
            let link = dataset.appending(path: name).path
            try? files.removeItem(atPath: link)
            try files.createSymbolicLink(atPath: link, withDestinationPath: target)
        }
        return ["database": database, "dataset": dataset.path, "thumbs": thumbs]
    }
}
