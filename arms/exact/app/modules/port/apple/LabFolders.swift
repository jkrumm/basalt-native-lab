import Foundation

/// The folders the port answers for: the lab home, the folder Exact gives `local/lab` for its data, and the photos the
/// iPhone's arms share in an App Group.
struct LabFolders {
  static let datasetGroup = "group.com.jkrumm.basaltlab"
  private static let imagesVariable = "LAB_DATASET_DIR"

  let home: URL
  /// The database and the thumbnails. Exact names this folder (apple/native-views/ModuleWorker.swift at the pin).
  let data: URL

  init() {
    home =
      ProcessInfo.processInfo.environment["BASALT_LAB_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
      ?? URL.homeDirectory.appending(path: "BasaltLab")
    var support = URL.applicationSupportDirectory
    #if os(macOS)
      support.append(path: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName)
    #endif
    data = support.appending(path: "modules/lab", directoryHint: .isDirectory)
  }

  /// Tells `local/lab` where the iPhone's photos are. A set `LAB_DATASET_DIR` wins; the Mac and the simulator read the
  /// lab home, and a build signed without the App Group finds none.
  func shareImages() {
    #if os(iOS) && !targetEnvironment(simulator)
      let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.datasetGroup)
      guard let images = group?.appending(path: "Library/dataset/images") else { return }
      setenv(Self.imagesVariable, images.path, 0)
    #endif
  }

  /// `--lab-reset`: the database, the thumbnails and the process's own web and image cache, all a first launch lacks.
  func wipe() throws {
    URLCache.shared.removeAllCachedResponses()
    guard FileManager.default.fileExists(atPath: data.path) else { return }
    try FileManager.default.removeItem(at: data)
  }
}
