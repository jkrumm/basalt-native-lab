import LabCore
import LabKit
import SwiftUI

/// One row of the palette.
enum PaletteItem: Identifiable {
    case command(LabAction)
    case move(to: Column)
    case card(Card, column: String)

    var id: String {
        switch self {
        case .command(let action): "command-\(action.rawValue)"
        case .move(let column): "move-\(column.id)"
        case .card(let card, _): "card-\(card.id)"
        }
    }

    var title: String {
        switch self {
        case .command(let action): action.title
        case .move(let column): "\(CardAction.move.title) \(column.title)"
        case .card(let card, _): card.title
        }
    }

    /// The commands the palette offers now.
    static func commands(_ model: AppModel) -> [PaletteItem] {
        let actions = LabAction.allCases
            .filter { $0 != .palette && $0 != .showWindow && model.isAvailable($0) }
            .map(PaletteItem.command)
        guard model.allows(.move) else { return actions }
        let selected = model.board.card(model.board.selection)?.columnId
        return actions + model.board.columns.filter { $0.id != selected }.map { .move(to: $0) }
    }
}

/// The fuzzy match of B4: a word of the query matches as a run of letters or in order with gaps.
enum FuzzyMatch {
    /// Higher is better, and more matched words always beat fewer; nil when no word matches.
    static func score(_ query: String, in text: String) -> Int? {
        let text = Array(text.lowercased())
        let scores = query.lowercased().split(separator: " ").compactMap { score(word: Array($0), in: text) }
        return scores.isEmpty ? nil : scores.count * 1000 + scores.reduce(0, +)
    }

    private static func score(word: [Character], in text: [Character]) -> Int? {
        func startsWord(_ index: Int) -> Bool { index == 0 || text[index - 1] == " " }
        if text.count >= word.count {
            let runs = (0...(text.count - word.count)).filter { text[$0..<$0 + word.count].elementsEqual(word) }
            if let run = runs.first(where: startsWord) ?? runs.first {
                return word.count * 4 + (startsWord(run) ? 4 : 0)
            }
        }
        var score = 0
        var next = 0
        for (index, character) in text.enumerated() where next < word.count && character == word[next] {
            score += startsWord(index) ? 2 : 1
            next += 1
        }
        return next == word.count ? score : nil
    }
}

/// Cmd-K: a field and the best matches among the commands and the cards. Arrows move, Return picks, Escape closes.
struct Palette: View {
    static let limit = 20

    let model: AppModel
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var typing: Bool

    private var board: BoardModel { model.board }

    var body: some View {
        let items = results
        VStack(spacing: 0) {
            TextField("Search cards and commands", text: typed)
                .textFieldStyle(.plain)
                .font(.title3)
                .padding(12)
                .focused($typing)
                .onSubmit { pick(items) }
                .onKeyPress(.upArrow) { step(-1, items.count) }
                .onKeyPress(.downArrow) { step(1, items.count) }
                .onExitCommand { close() }
            Divider()
            ScrollViewReader { proxy in
                List(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                        .listRowBackground(index == highlighted ? Color.accentColor.opacity(0.25) : .clear)
                        .contentShape(.rect)
                        .onTapGesture {
                            highlighted = index
                            pick(items)
                        }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onChange(of: highlighted) {
                    if items.indices.contains(highlighted) { proxy.scrollTo(items[highlighted].id) }
                }
            }
            .frame(height: 320)
            .overlay {
                if items.isEmpty { ContentUnavailableView.search(text: query) }
            }
        }
        .frame(width: 520)
        .floatingSurface()
        .padding(.top, 40)
        .onAppear { typing = true }
    }

    private func row(_ item: PaletteItem) -> some View {
        HStack {
            Text(item.title).lineLimit(1)
            Spacer()
            switch item {
            case .command, .move: Text("Command").foregroundStyle(.secondary)
            case .card(_, let column): Text(column).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var results: [PaletteItem] {
        let commands = PaletteItem.commands(model)
        guard !query.isEmpty else { return commands }
        let names = Dictionary(uniqueKeysWithValues: board.columns.map { ($0.id, $0.title) })
        let cards = board.allCards.map { PaletteItem.card($0, column: names[$0.columnId] ?? "") }
        return (commands + cards)
            .enumerated()
            .compactMap { order, item in
                FuzzyMatch.score(query, in: item.title).map { (item: item, score: $0, order: order) }
            }
            .sorted { ($1.score, $0.order) < ($0.score, $1.order) }
            .prefix(Self.limit)
            .map(\.item)
    }

    private var typed: Binding<String> {
        Binding {
            query
        } set: { text in
            model.react {
                query = text
                highlighted = 0
            }
        }
    }

    private func step(_ by: Int, _ count: Int) -> KeyPress.Result {
        model.react { highlighted = max(0, min(highlighted + by, count - 1)) }
        return .handled
    }

    private func close() {
        model.react { board.paletteOpen = false }
    }

    private func pick(_ items: [PaletteItem]) {
        guard items.indices.contains(highlighted) else { return }
        let item = items[highlighted]
        close()
        switch item {
        case .command(let action): model.perform(action)
        case .move(let column): model.moveSelectedCard(to: column.id)
        case .card(let card, _):
            model.react {
                model.searchText = ""
                board.open(card.id)
            }
        }
    }
}
