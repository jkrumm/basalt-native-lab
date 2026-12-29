internal import Foundation
internal import LabCore
internal import NitroModules

final class HybridLabStore: HybridLabStoreSpec {
  private var core: Core?

  func open(database: String, dataset: String, thumbs: String) throws {
    core = try Core.open(dbPath: database, datasetDir: dataset, cacheDir: thumbs)
  }

  private func opened() throws -> Core {
    guard let core else { throw RuntimeError("the core is not open") }
    return core
  }

  func photoCount() throws -> Double {
    Double(try opened().catalogueCount())
  }

  func cardCount() throws -> Double {
    let core = try opened()
    return Double(try core.columns().reduce(0) { total, column in total + (try core.cards(columnId: column.id).count) })
  }

  func chapterCount() throws -> Double {
    Double(try opened().readerChapters().count)
  }

  func setControl(control: LabCoreControl) throws {
    let core = try opened()
    switch control {
    case .ballast: core.setControl(control: .ballast)
    case .inputDelay: core.setControl(control: .inputDelay)
    case .stall:
      core.setControl(control: .stall)
      Clock.shared.everyFrame = { if core.stallTick() { Signposts.stall() } }
    }
  }

  func inputDelay() throws {
    _ = try opened().inputDelay()
  }
}
