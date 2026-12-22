import Foundation

/// R5: the matches of a query over the text as it is rendered, one entry per match.
struct ReaderFind {
    private let texts: [(section: Int, text: String)]

    init(_ sections: [ReaderSection]) {
        texts = sections.map { ($0.id, Self.plainText($0.markdown)) }
    }

    /// The section of every match, in reading order.
    func matches(_ query: String) -> [Int] {
        guard !query.isEmpty else { return [] }
        var found: [Int] = []
        for (section, text) in texts {
            var rest = text.startIndex..<text.endIndex
            while let match = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: rest) {
                found.append(section)
                rest = match.upperBound..<text.endIndex
            }
        }
        return found
    }

    /// The Markdown without its syntax, a line per block, so no match spans two blocks.
    private static func plainText(_ markdown: String) -> String {
        guard let parsed = try? AttributedString(markdown: markdown) else { return markdown }
        var text = ""
        var block: PresentationIntent?
        for run in parsed.runs {
            if run.presentationIntent != block {
                text += "\n"
                block = run.presentationIntent
            }
            text += String(parsed[run.range].characters)
        }
        return text
    }
}
