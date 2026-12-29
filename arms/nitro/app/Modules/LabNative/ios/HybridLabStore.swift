internal import Foundation
internal import LabCore
internal import NitroModules

final class HybridLabStore: HybridLabStoreSpec {
  private var core: Core?
  private var thumbs: Thumbs?

  func open(database: String, dataset: String, thumbs: String) throws {
    let opened = try Core.open(dbPath: database, datasetDir: dataset, cacheDir: thumbs)
    core = opened
    self.thumbs = Thumbs(core: opened)
  }

  private func opened() throws -> Core {
    guard let core else { throw RuntimeError("the core is not open") }
    return core
  }

  func photoCount() throws -> Double {
    Double(try opened().catalogueCount())
  }

  func photos() -> any Promise<[LabPhoto]> {
    let core = core
    return .async(.userInitiated) {
      guard let core else { throw RuntimeError("the core is not open") }
      return try core.cataloguePage(offset: 0, limit: core.catalogueCount()).map {
        LabPhoto(
          id: $0.id, title: $0.title, author: $0.author, authorUrl: $0.authorUrl, licence: $0.licence,
          landingUrl: $0.landingUrl)
      }
    }
  }

  func thumbPath(id: String, pixelSize: Double, owner: Double) -> any Promise<String> {
    let thumbs = thumbs
    return .async {
      guard let thumbs else { throw RuntimeError("the core is not open") }
      return try await thumbs.path(id: id, pixelSize: UInt32(pixelSize), owner: Int(owner))
    }
  }

  func cancelThumb(id: String, pixelSize: Double, owner: Double) throws {
    thumbs?.cancel(id: id, pixelSize: UInt32(pixelSize), owner: Int(owner))
  }

  func cardCount() throws -> Double {
    let core = try opened()
    return Double(try core.columns().reduce(0) { total, column in total + (try core.cards(columnId: column.id).count) })
  }

  func chapterCount() throws -> Double {
    Double(try opened().readerChapters().count)
  }

  func columns() throws -> [LabColumn] {
    try opened().columns().map { LabColumn(id: Double($0.id), title: $0.title) }
  }

  func cards(columnId: Double) throws -> [LabCard] {
    try opened().cards(columnId: UInt32(columnId)).map { card in
      LabCard(
        id: Double(card.id), columnId: Double(card.columnId), position: Double(card.position),
        title: card.title, body: card.body, label: card.label)
    }
  }

  func moveCard(id: Double, toColumn: Double, position: Double) throws {
    try opened().moveCard(id: UInt32(id), toColumn: UInt32(toColumn), toPosition: UInt32(position))
  }

  func renameCard(id: Double, title: String) throws {
    try opened().renameCard(id: UInt32(id), title: title)
  }

  func duplicateCard(id: Double) throws {
    _ = try opened().duplicateCard(id: UInt32(id))
  }

  func deleteCard(id: Double) throws {
    try opened().deleteCard(id: UInt32(id))
  }

  func undo() throws -> Bool {
    try opened().undo()
  }

  func redo() throws -> Bool {
    try opened().redo()
  }

  func chapterText(index: Double) throws -> String {
    try opened().readerChapter(index: UInt32(index)).text
  }

  func series() throws -> [LabDay] {
    try opened().readerSeries().map { LabDay(date: $0.date, value: $0.value) }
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
