import Foundation
import LabCore

/// The open core of one arm, and the photo count the menu bar extra shows. The cards are the board's to count.
public struct LabLibrary: Sendable {
    public let core: Core
    public let photos: Int

    /// Opens the core for `paths`, honouring the port's reset and control. `manifest` and `reader` are the bundled files;
    /// `LAB_MANIFEST` overrides the first.
    public static func open(paths: LabPaths, port: LabPort, manifest: URL, reader: URL) throws -> LabLibrary {
        if port.reset { try paths.wipe() }
        let manifest = ProcessInfo.processInfo.environment["LAB_MANIFEST"].map { URL(fileURLWithPath: $0) } ?? manifest
        try paths.assembleDataset(manifest: manifest, reader: reader)
        let core = try Core.open(
            dbPath: paths.database.path, datasetDir: paths.dataset.path, cacheDir: paths.thumbnails.path)
        switch port.control {
        case .stall: core.setControl(control: .stall)
        case .ballast: core.setControl(control: .ballast)
        case .inputDelay: core.setControl(control: .inputDelay)
        case nil: break
        }
        return LabLibrary(core: core, photos: Int(try core.catalogueCount()))
    }

    /// `10,000 photos, 800 cards`.
    public func summary(cards: Int) -> String {
        "\(Self.grouped(photos)) photos, \(Self.grouped(cards)) cards"
    }

    public static func grouped(_ count: Int) -> String {
        count.formatted(.number.locale(Locale(identifier: "en_US")))
    }
}
