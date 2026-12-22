import LabCore
import LabKit
import SwiftUI

/// SPEC R1 to R6: the chart, then the chapters as one lazy column of sections, the contents beside it.
struct ReaderView: View {
    let model: AppModel

    @State private var sections: [ReaderSection] = []
    @State private var points: [SeriesPoint] = []
    @State private var failure: String?

    @State private var finding = false
    @State private var focusRequest = 0
    @State private var find: ReaderFind?
    @State private var query = ""
    @State private var matches: [Int] = []
    @State private var current = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BasaltTokens.rhythm2) {
                    SeriesChart(points: points)
                    ForEach(sections) { section in
                        SectionText(markdown: section.markdown)
                            .id(section.id)
                    }
                }
                .frame(maxWidth: 720)
                .padding(BasaltTokens.rhythm3)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if finding {
                    FindBar(
                        query: $query, count: matches.count, current: current, focusRequest: focusRequest,
                        step: { step($0, proxy) }, close: { model.react { finding = false } })
                }
            }
            .inspector(isPresented: .constant(true)) {
                TocView(headings: ReaderSections.contents(sections)) { id in
                    model.react { proxy.scrollTo(id, anchor: .top) }
                }
                .inspectorColumnWidth(min: 200, ideal: 240, max: 320)
            }
            .onChange(of: query) {
                model.react {
                    matches = find?.matches(query) ?? []
                    current = 0
                    show(proxy)
                }
            }
            .onChange(of: model.searchRequests) {
                open()
            }
            .onChange(of: model.findNextRequests) { step(1, proxy) }
            .onChange(of: model.findPreviousRequests) { step(-1, proxy) }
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
        guard let core = model.library?.core else { return }
        do {
            let chapters = try core.readerChapters().indices.map { try core.readerChapter(index: UInt32($0)).text }
            sections = ReaderSections.split(chapters)
            points = try core.readerSeries()
        } catch {
            failure = String(describing: error)
        }
    }

    private func open() {
        // Parsed on the first find only.
        if find == nil { find = ReaderFind(sections) }
        finding = true
        focusRequest += 1
    }

    private func step(_ by: Int, _ proxy: ScrollViewProxy) {
        guard !matches.isEmpty else { return }
        model.react {
            current = (current + by + matches.count) % matches.count
            show(proxy)
        }
    }

    private func show(_ proxy: ScrollViewProxy) {
        guard matches.indices.contains(current) else { return }
        proxy.scrollTo(matches[current], anchor: .top)
    }
}
