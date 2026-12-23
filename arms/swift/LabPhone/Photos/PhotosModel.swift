import Foundation
import LabCore
import Observation

/// The catalogue, the selection and whether the viewer is up.
@Observable
final class PhotosModel {
    /// The photos the search field leaves, in catalogue order.
    private(set) var visible: [Photo] = []
    private(set) var loaded = false
    /// Why the catalogue could not be read.
    private(set) var failure: String?
    /// P5: a tap toggles a photo instead of opening it.
    private(set) var selecting = false
    private(set) var selection: Set<String> = []
    /// The photo the viewer and the info sheet are about.
    private(set) var current: String?
    var viewing = false

    /// Observed: the view shows the grid once this is set.
    private(set) var loader: ThumbnailLoader?
    @ObservationIgnored private var all: [Photo] = []
    @ObservationIgnored private var positions: [String: Int] = [:]
    @ObservationIgnored private var query = ""

    var currentPhoto: Photo? {
        current.flatMap { positions[$0] }.map { visible[$0] }
    }

    func position(of id: String?) -> Int? {
        id.flatMap { positions[$0] }
    }

    func load(core: Core) async {
        guard !loaded else { return }
        loader = ThumbnailLoader(core: core)
        do {
            show(try await Self.catalogue(core))
        } catch {
            failure = String(describing: error)
            FileHandle.standardError.write(Data("lab: catalogue: \(error)\n".utf8))
        }
    }

    func show(_ photos: [Photo]) {
        all = photos
        loaded = true
        failure = nil
        apply()
    }

    func filter(_ text: String) {
        guard text != query else { return }
        query = text
        apply()
    }

    func tap(_ id: String) {
        if selecting {
            selection.formSymmetricDifference([id])
        } else {
            current = id
            viewing = true
        }
    }

    /// The viewer moved to another photo, by swipe or filmstrip.
    func view(_ id: String) {
        current = id
    }

    func toggleSelecting() {
        selecting.toggle()
        selection = []
    }

    private func apply() {
        visible =
            query.isEmpty
            ? all
            : all.filter {
                $0.title.localizedStandardContains(query) || $0.author.localizedStandardContains(query)
            }
        positions = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($1.id, $0) })
        selection.formIntersection(positions.keys)
        if position(of: current) == nil {
            current = nil
            viewing = false
        }
    }

    @concurrent private static func catalogue(_ core: Core) async throws -> [Photo] {
        try core.cataloguePage(offset: 0, limit: core.catalogueCount())
    }
}
