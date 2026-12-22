import Foundation

/// One `StructuredText` of the Reader: the text under one heading, small enough to lay out as it scrolls in.
struct ReaderSection: Identifiable, Equatable {
    let id: Int
    /// The level of the heading that opens it; 3 where a long section is cut.
    let level: Int
    let title: String
    /// Its slice of the corpus: the sources joined are the chapters joined.
    let source: String
    /// The source as rendered: fences cut to their language, the chapter's link definitions appended.
    let markdown: String

    /// What the scroll proxy jumps to. A string, so it matches no row of the contents list, which the proxy sees too.
    var anchor: String { Self.anchor(id) }

    static func anchor(_ id: Int) -> String { "section-\(id)" }
}

enum ReaderSections {
    /// Above this a level-2 section is cut again at its level-3 headings.
    static let longSection = 2000

    /// The chapters in order, split at level-1 and level-2 headings.
    static func split(_ chapters: [String]) -> [ReaderSection] {
        var sections: [ReaderSection] = []
        for chapter in chapters {
            let lines = lines(of: chapter)
            let definitions = lines.filter(isLinkDefinition).joined()
            for block in blocks(lines, opening: 1...2).flatMap(cutLong) {
                let source = block.joined()
                let heading = heading(block.first ?? "")
                sections.append(
                    ReaderSection(
                        id: sections.count, level: heading?.level ?? 1, title: heading?.title ?? "", source: source,
                        markdown: linksJoined(fencesCut(source)) + "\n\n" + definitions))
            }
        }
        return sections
    }

    /// The sections the table of contents lists (R6).
    static func contents(_ sections: [ReaderSection]) -> [ReaderSection] {
        sections.filter { $0.level <= 2 }
    }

    /// The lines with their ends, so joining them gives the text back.
    private static func lines(of text: String) -> [String] {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) + "\n" }
        if let last = lines.popLast() { lines.append(String(last.dropLast())) }
        return lines.filter { !$0.isEmpty }
    }

    /// Cuts before every heading of `levels` that is not inside a code fence.
    private static func blocks(_ lines: [String], opening levels: ClosedRange<Int>) -> [[String]] {
        var blocks: [[String]] = []
        var block: [String] = []
        var fenced = false
        for line in lines {
            if isFence(line) { fenced.toggle() }
            if !fenced, let level = heading(line)?.level, levels.contains(level), !block.isEmpty {
                blocks.append(block)
                block = []
            }
            block.append(line)
        }
        if !block.isEmpty { blocks.append(block) }
        return blocks
    }

    /// A long section as runs of its level-3 parts, each run within the limit where the parts allow.
    private static func cutLong(_ block: [String]) -> [[String]] {
        guard words(block) > longSection else { return [block] }
        var runs: [[String]] = []
        for part in blocks(block, opening: 3...3) {
            if let last = runs.last, words(last) + words(part) <= longSection {
                runs[runs.count - 1] += part
            } else {
                runs.append(part)
            }
        }
        return runs
    }

    private static func words(_ lines: [String]) -> Int {
        lines.reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count }
    }

    private static func isFence(_ line: String) -> Bool {
        // A fence can sit inside a list or a block quote.
        line.drop(while: { $0 == " " || $0 == ">" }).hasPrefix("```")
    }

    private static func isLinkDefinition(_ line: String) -> Bool {
        line.hasPrefix("[") && line.contains("]: ")
    }

    private static func heading(_ line: String) -> (level: Int, title: String)? {
        let level = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(level), line.dropFirst(level).first == " " else { return nil }
        let title = line.dropFirst(level).replacingOccurrences(of: "`", with: "")
        return (level, title.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Foundation drops the line break inside a link's text, so its words would run together.
    private static func linksJoined(_ text: String) -> String {
        text.replacing(/\[[^\[\]]*\n[^\[\]]*\][\[(]/) { $0.output.replacing(/\n[> ]*/, with: " ") }
    }

    /// mdBook writes `rust,ignore`; the highlighter knows `rust`.
    private static func fencesCut(_ text: String) -> String {
        lines(of: text).map { line in
            guard isFence(line), let comma = line.firstIndex(of: ",") else { return line }
            return String(line[..<comma]) + "\n"
        }.joined()
    }
}
