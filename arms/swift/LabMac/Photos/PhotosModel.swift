import AppKit
import LabCore
import Observation

/// The catalogue, the selection and whether the viewer is up. The app model owns it, so the menu reaches it and a visit
/// to another screen keeps it.
@Observable
final class PhotosModel {
    /// The photos the search field leaves, in catalogue order.
    private(set) var visible: [Photo] = []
    private(set) var loaded = false
    /// Why the catalogue could not be read.
    private(set) var failure: String?
    private(set) var selection: Set<String> = []
    /// The photo the viewer, the keys and the info panel are about.
    private(set) var current: String?
    private(set) var viewing = false
    var showsInfo = false
    /// Counts the requests to toggle fit and 1:1 (View menu).
    private(set) var actualSizeRequests = 0

    /// Observed: the view shows the grid once this is set.
    private(set) var loader: ThumbnailLoader?
    @ObservationIgnored private var all: [Photo] = []
    @ObservationIgnored private var positions: [String: Int] = [:]
    @ObservationIgnored private var anchor: String?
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

    /// A click: alone it selects one, with command it toggles, with shift it selects from the last plain or command click.
    func click(_ id: String, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.shift), let from = position(of: anchor), let to = position(of: id) {
            selection = Set(visible[min(from, to)...max(from, to)].map(\.id))
        } else if modifiers.contains(.command) {
            selection.formSymmetricDifference([id])
            anchor = id
        } else {
            selection = [id]
            anchor = id
        }
        current = id
    }

    func step(_ delta: Int) {
        guard !visible.isEmpty else { return }
        let next = position(of: current).map { min(max($0 + delta, 0), visible.count - 1) } ?? 0
        click(visible[next].id, modifiers: [])
    }

    func open(_ id: String? = nil) {
        guard let id = id ?? current ?? visible.first?.id else { return }
        if !selection.contains(id) { click(id, modifiers: []) }
        current = id
        viewing = true
    }

    func close() {
        viewing = false
    }

    func toggleActualSize() {
        actualSizeRequests += 1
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
