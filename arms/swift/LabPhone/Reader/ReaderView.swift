import LabCore
import LabKit
import SwiftUI

/// SPEC R1 to R6: the chart, then the chapters as one list row per section; the contents open in a sheet.
/// A `List`, not a `LazyVStack`: far jumps in a lazy stack left the screen blank or short of the row.
struct ReaderView: View {
    @Bindable var model: PhoneModel

    @State private var sections: [ReaderSection] = []
    @State private var points: [SeriesPoint] = []
    @State private var failure: String?

    @State private var contents: Contents?
    @State private var finding = false
    @State private var focusRequest = 0
    @State private var find: ReaderFind?
    @State private var matches: [ReaderHit] = []
    @State private var current = 0
    @State private var mark: ReaderMark?
    /// The row the list is asked to show next.
    @State private var target: Jump?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Group {
                    SeriesChart(points: points)
                    // The navigation bar's search field and the bar's own field are one query.
                    ForEach(ReaderRow.list(sections, mark: finding || !model.searchText.isEmpty ? mark : nil)) {
                        ReaderRowView(row: $0)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowInsets(
                    EdgeInsets(
                        top: BasaltTokens.rhythm1, leading: BasaltTokens.rhythm2, bottom: BasaltTokens.rhythm1,
                        trailing: BasaltTokens.rhythm2))
            }
            .listStyle(.plain)
            // A finger on the list ends a jump, or the next pass would pull it back.
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { target = nil }
            }
            // Rows not yet laid out have estimated heights, so one scroll to a far row lands short; each further one
            // lands nearer.
            .task(id: target) {
                guard let target else { return }
                for _ in 0..<8 where !Task.isCancelled {
                    proxy.scrollTo(target.anchor, anchor: target.point)
                    try? await Task.sleep(for: .milliseconds(200))
                }
                if !Task.isCancelled { self.target = nil }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // The navigation bar's search field and the bar's own field are one query.
            if finding || !model.searchText.isEmpty {
                FindBar(
                    query: $model.searchText, count: matches.count, current: current,
                    focusRequest: focusRequest, step: step, close: close)
            }
        }
        .toolbar {
            Button("Find in Document", systemImage: "doc.text.magnifyingglass") {
                model.react {
                    finding = true
                    focusRequest += 1
                }
            }
            Button("Table of Contents", systemImage: "list.bullet") {
                model.react { contents = Contents(headings: ReaderSections.contents(sections)) }
            }
        }
        .detailSheet(item: $contents) { item in
            TocView(headings: item.headings) { id in
                model.react {
                    contents = nil
                    target = Jump(anchor: ReaderSection.anchor(id), point: .top)
                }
            }
        }
        // `initial` for a query typed on another tab; an empty one at appear is no input to react to.
        .onChange(of: model.searchText, initial: true) { old, query in
            if old != query || !query.isEmpty { model.react(search) }
        }
        .overlay {
            if let failure {
                ContentUnavailableView("Can’t Open the Reader", systemImage: "book", description: Text(failure))
            }
        }
        .environment(
            \.openURL,
            // The book's links between its own pages lead nowhere here.
            OpenURLAction { $0.scheme == nil ? .discarded : .systemAction }
        )
        .onAppear(perform: load)
    }

    private func load() {
        guard sections.isEmpty, let core = model.library?.core else { return }
        do {
            let chapters = try core.readerChapters().indices.map { try core.readerChapter(index: UInt32($0)).text }
            sections = ReaderSections.split(chapters)
            points = try core.readerSeries()
        } catch {
            failure = String(describing: error)
        }
    }

    private func search() {
        load()
        // Parsed on the first query only.
        if find == nil, !model.searchText.isEmpty { find = ReaderFind(sections) }
        matches = find?.matches(model.searchText) ?? []
        current = 0
        show()
    }

    private func close() {
        model.react {
            finding = false
            focusRequest = 0
            model.searchText = ""
        }
    }

    private func step(_ by: Int) {
        guard !matches.isEmpty else { return }
        model.react {
            current = (current + by + matches.count) % matches.count
            show()
        }
    }

    private func show() {
        guard let find, matches.indices.contains(current) else {
            mark = nil
            return
        }
        let shown = find.mark(matches[current])
        mark = shown
        target = Jump(anchor: shown.anchor, point: UnitPoint(x: 0, y: shown.fraction))
    }
}

private struct Jump: Equatable {
    let anchor: String
    let point: UnitPoint
}

/// The sheet's item.
private struct Contents: Identifiable {
    let id = 0
    let headings: [ReaderSection]
}
