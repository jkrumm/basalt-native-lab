internal import Foundation

/// The App Group the iPhone arms share the photos through; `make dataset-phone` fills `<group>/Library/dataset`.
private let datasetGroup = "group.com.jkrumm.basaltlab"

/// The arm's data under Application Support, the images in the shared group. `BASALT_LAB_HOME`, `LAB_DB`,
/// `LAB_DATASET_DIR` and `LAB_MANIFEST` override, which a simulator run uses.
enum Paths {
  struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  static func prepare(reset: Bool) throws -> LabPaths {
    let files = FileManager.default
    let environment = ProcessInfo.processInfo.environment
    let home =
      environment["BASALT_LAB_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
      ?? URL.applicationSupportDirectory.appending(path: "BasaltLab", directoryHint: .isDirectory)
    let data = home.appending(path: "arms/nitro-ios", directoryHint: .isDirectory)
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

    if reset {
      for path in ["", "-wal", "-shm"].map({ database + $0 }) + [thumbs] where files.fileExists(atPath: path) {
        try files.removeItem(atPath: path)
      }
    }
    try files.createDirectory(at: dataset, withIntermediateDirectories: true)
    guard let resources = Bundle.module.resourcePath else { throw Failure(description: "no module resources") }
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
    return LabPaths(database: database, dataset: dataset.path, thumbs: thumbs)
  }
}
