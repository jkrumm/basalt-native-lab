import Foundation

/// R5: one match: its section, the block of that section as parsed, and its characters in the block.
struct ReaderHit: Equatable {
    let section: Int
    let block: Int
    let offset: Int
    let length: Int
}

/// The section of one match, cut around the block that holds it: the block is a row of its own to scroll to and mark.
struct ReaderMark {
    let hit: ReaderHit
    let before: AttributedString?
    let block: AttributedString
    let after: AttributedString?
    /// The match, in `block`.
    let match: Range<AttributedString.Index>
    /// A code block is drawn by the arm while marked: Textual's highlighter drops the mark's background.
    let isCode: Bool
    /// How far down the block the match is, 0 to 1. As the scroll anchor it keeps the match on screen.
    let fraction: Double

    /// The row that holds the match. The section's first row keeps the section's anchor.
    var anchor: String {
        let section = ReaderSection.anchor(hit.section)
        return before == nil ? section : "\(section)-match"
    }
}

/// R5: the matches of a query over the text as it is rendered, one entry per match.
struct ReaderFind {
    private let sections: [(markdown: String, blocks: [String])]

    init(_ sections: [ReaderSection]) {
        self.sections = sections.map { section in
            let parsed = Self.parse(section.markdown)
            let blocks = parsed.runs[\.presentationIntent].map { String(parsed[$0.1].characters) }
            return (section.markdown, blocks)
        }
    }

    /// Every match, in reading order. No match spans two blocks.
    func matches(_ query: String) -> [ReaderHit] {
        guard !query.isEmpty else { return [] }
        var found: [ReaderHit] = []
        for (section, entry) in sections.enumerated() {
            for (block, text) in entry.blocks.enumerated() {
                var rest = text.startIndex..<text.endIndex
                while let match = text.range(
                    of: query, options: [.caseInsensitive, .diacriticInsensitive], range: rest)
                {
                    found.append(
                        ReaderHit(
                            section: section, block: block,
                            offset: text.distance(from: text.startIndex, to: match.lowerBound),
                            length: text.distance(from: match.lowerBound, to: match.upperBound)))
                    rest = match.upperBound..<text.endIndex
                }
            }
        }
        return found
    }

    /// The position of one of `matches`. The cut falls between top-level blocks, so lists and tables stay whole; a code
    /// block is cut out by itself.
    func mark(_ hit: ReaderHit) -> ReaderMark {
        let parsed = Self.parse(sections[hit.section].markdown)
        let blocks = parsed.runs[\.presentationIntent].map { (intent: $0.0, range: $0.1) }
        let leaf = blocks[hit.block]
        let isCode = leaf.intent?.components.contains { if case .codeBlock = $0.kind { true } else { false } } ?? false
        var cut = leaf.range
        if !isCode, let root = leaf.intent?.components.last?.identity {
            let same = blocks.filter { $0.intent?.components.last?.identity == root }
            cut = same[0].range.lowerBound..<same[same.count - 1].range.upperBound
        }
        let characters = parsed.characters
        var block = AttributedString(parsed[cut])
        if isCode, block.characters.last == "\n" { block.characters.removeLast() }
        let start = characters.distance(from: cut.lowerBound, to: leaf.range.lowerBound) + hit.offset
        let lower = block.characters.index(block.startIndex, offsetBy: start)
        let upper = block.characters.index(lower, offsetBy: hit.length)
        // Code by its line, prose by its character.
        let fraction: Double
        if isCode {
            let lines = block.characters.reduce(into: 1) { if $1 == "\n" { $0 += 1 } }
            let line = block.characters[..<lower].reduce(into: 0) { if $1 == "\n" { $0 += 1 } }
            fraction = lines > 1 ? Double(line) / Double(lines - 1) : 0
        } else {
            fraction = Double(start) / Double(max(1, block.characters.count))
        }
        return ReaderMark(
            hit: hit,
            before: cut.lowerBound > parsed.startIndex ? AttributedString(parsed[..<cut.lowerBound]) : nil,
            block: block,
            after: cut.upperBound < parsed.endIndex ? AttributedString(parsed[cut.upperBound...]) : nil,
            match: lower..<upper, isCode: isCode, fraction: fraction)
    }

    private static func parse(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
    }
}
