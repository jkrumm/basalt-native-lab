import LabCore
import LabKit
import SwiftUI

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

/// A card action on the selected card, as the sheet offers it.
struct SearchCommand: Identifiable {
    let action: CardAction
    /// The column of `move`.
    var column: Column?

    var id: String { "\(action.id)-\(column?.id ?? 0)" }
    var title: String { column.map { "\(action.title) \($0.title)" } ?? action.title }

    /// The actions allowed now, `move` once for every other column.
    static func allowed(on board: BoardModel) -> [SearchCommand] {
        let selected = board.card(board.selection)
        return CardAction.allCases
            .filter { board.allows($0, on: selected?.id) }
            .flatMap { action in
                action == .move
                    ? board.columns.filter { $0.id != selected?.columnId }.map {
                        SearchCommand(action: action, column: $0)
                    }
                    : [SearchCommand(action: action)]
            }
    }
}

/// B4: a field, the actions of the selected card and the best matching cards, in a sheet (SH5). Return picks the first
/// matching card.
struct SearchSheet: View {
    static let limit = 20

    let model: PhoneModel
    @State private var query = ""
    @FocusState private var typing: Bool

    private var board: BoardModel { model.board }

    var body: some View {
        let cards = results
        let names = Dictionary(uniqueKeysWithValues: board.columns.map { ($0.id, $0.title) })
        VStack(spacing: 0) {
            TextField("Search cards", text: typed)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($typing)
                .onSubmit { if let first = cards.first { pick(first) } }
                .padding()
            let commands = self.commands
            List {
                if !commands.isEmpty {
                    Section("Commands") {
                        ForEach(commands) { command in
                            Button(command.title) { run(command) }
                        }
                    }
                }
                Section("Cards") {
                    ForEach(cards, id: \.id) { card in
                        Button {
                            pick(card)
                        } label: {
                            LabeledContent(card.title, value: names[card.columnId] ?? "")
                        }
                        .tint(.primary)
                    }
                }
            }
            .listStyle(.plain)
            .overlay {
                if cards.isEmpty && commands.isEmpty && !query.isEmpty { ContentUnavailableView.search(text: query) }
            }
        }
        .onAppear { typing = true }
    }

    private var results: [Card] {
        guard !query.isEmpty else { return Array(board.allCards.prefix(Self.limit)) }
        return board.allCards
            .enumerated()
            .compactMap { order, card in
                FuzzyMatch.score(query, in: card.title).map { (card: card, score: $0, order: order) }
            }
            .sorted { ($1.score, $0.order) < ($0.score, $1.order) }
            .prefix(Self.limit)
            .map(\.card)
    }

    private var commands: [SearchCommand] {
        let allowed = SearchCommand.allowed(on: board)
        guard !query.isEmpty else { return allowed }
        return allowed.filter { FuzzyMatch.score(query, in: $0.title) != nil }
    }

    private func run(_ command: SearchCommand) {
        model.react {
            board.search = nil
            guard let id = board.selection else { return }
            if let column = command.column {
                board.move(id, toColumn: column.id)
                return
            }
            // A sheet or a field opened by the action waits for this sheet to go.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                model.react { board.perform(command.action, on: id) }
            }
        }
    }

    private var typed: Binding<String> {
        Binding {
            query
        } set: { text in
            model.react { query = text }
        }
    }

    private func pick(_ card: Card) {
        model.react {
            board.search = nil
            model.searchText = ""
            board.open(card.id)
        }
    }
}
