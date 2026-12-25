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
    @State private var jumping: Task<Void, Never>?
    @State private var tops = SectionTops()
    @State private var focusRequest = 0
    @State private var find: ReaderFind?
    @State private var query = ""
    @State private var matches: [ReaderHit] = []
    @State private var current = 0
    @State private var mark: ReaderMark?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BasaltTokens.rhythm2) {
                    SeriesChart(points: points)
                    ForEach(ReaderRow.list(sections, mark: finding ? mark : nil)) { row in
                        ReaderRowView(row: row)
                            .onGeometryChange(for: CGFloat.self) {
                                $0.frame(in: .scrollView).minY
                            } action: {
                                tops.value[row.id] = $0
                            }
                            .onDisappear { tops.value[row.id] = nil }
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
                    model.react { jump(to: ReaderSection.anchor(id), at: .top, proxy) }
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

    /// A lazy section has no height until it is on screen and its Markdown parsed, so one jump far ahead lands short.
    /// Each pass lays out what it reached and lands nearer; it ends when the target stands still on screen.
    private func jump(to anchor: String, at point: UnitPoint, _ proxy: ScrollViewProxy) {
        jumping?.cancel()
        jumping = Task {
            var previous: CGFloat?
            for _ in 0..<30 where !Task.isCancelled {
                proxy.scrollTo(anchor, anchor: point)
                try? await Task.sleep(for: .milliseconds(200))
                let top = tops.value[anchor]
                if let top, let previous, abs(top - previous) < 1 { break }
                previous = top
            }
        }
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
        guard let find, matches.indices.contains(current) else {
            mark = nil
            return
        }
        let shown = find.mark(matches[current])
        mark = shown
        jump(to: shown.anchor, at: UnitPoint(x: 0, y: shown.fraction), proxy)
    }
}

/// Where the sections on screen start. A plain box: writing it while scrolling redraws nothing.
private final class SectionTops {
    var value: [String: CGFloat] = [:]
}
