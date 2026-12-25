import Foundation
import Testing

@testable import LabMac

@MainActor
struct ReaderTests {
    /// The chapters the app ships, in file-name order as the core reads them.
    private func corpus() throws -> [String] {
        let folder = try #require(Bundle.main.resourceURL).appending(path: "reader/chapters")
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { try String(contentsOf: $0, encoding: .utf8) }
    }

    @Test func readerSectionsCoverCorpus() throws {
        let chapters = try corpus()
        let sections = ReaderSections.split(chapters)
        #expect(sections.map(\.source).joined() == chapters.joined())
        #expect(sections.count > chapters.count)
        #expect(sections.map(\.id) == Array(sections.indices))
        #expect(sections.allSatisfy { !$0.markdown.contains("rust,") })
    }

    @Test func readerFindCounts() throws {
        let sections = ReaderSections.split([
            "# One\n\n**Owner**ship and `owner`.\n\n## Two\n\nOWNER, [a link](https://example.com/owner).\n"
        ])
        let find = ReaderFind(sections)
        #expect(find.matches("owner").map(\.section) == [0, 0, 1])
        #expect(find.matches("ownership").map(\.section) == [0])
        // Not across two blocks, and not in the syntax.
        #expect(find.matches("OneOwner").isEmpty)
        #expect(find.matches("**").isEmpty)
        #expect(find.matches("").isEmpty)
        #expect(!ReaderFind(ReaderSections.split(try corpus())).matches("ownership").isEmpty)
    }

    /// R5: the position of a match, which the view scrolls to and marks.
    @Test func readerFindPosition() throws {
        let code = "```rust\nfn a() {}\nfn needle() {}\nfn c() {}\n```"
        let sections = ReaderSections.split([
            "# One\n\nFirst paragraph.\n\n- a needle here\n- and more\n\n\(code)\n\nLast needle.\n"
        ])
        let find = ReaderFind(sections)
        let hits = find.matches("needle")
        #expect(hits.count == 3)

        let list = find.mark(hits[0])
        #expect(String(list.block[list.match].characters) == "needle")
        // The list is one piece, between the text around it.
        #expect(String(list.block.characters) == "a needle hereand more")
        #expect(String(try #require(list.before).characters) == "OneFirst paragraph.")
        #expect(list.anchor == "section-0-match")
        #expect(list.fraction > 0 && list.fraction < 0.2)

        let fence = find.mark(hits[1])
        #expect(fence.isCode)
        #expect(String(fence.block[fence.match].characters) == "needle")
        #expect(fence.fraction == 0.5)

        let last = find.mark(hits[2])
        #expect(last.after == nil)
        #expect(ReaderRow.list(sections, mark: last).map(\.id) == ["section-0", "section-0-match"])

        let first = find.mark(try #require(find.matches("One").first))
        #expect(first.anchor == "section-0")
    }

    @Test func readerTocTargets() throws {
        let chapters = try corpus()
        let sections = ReaderSections.split(chapters)
        let contents = ReaderSections.contents(sections)
        // Every level-1 and level-2 heading outside a fence, each opening the section its row jumps to.
        var fenced = false
        let headings = chapters.flatMap { $0.split(separator: "\n") }.filter { line in
            if line.drop(while: { $0 == " " }).hasPrefix("```") { fenced.toggle() }
            return !fenced && (line.hasPrefix("# ") || line.hasPrefix("## "))
        }
        #expect(contents.count == headings.count)
        for (row, heading) in zip(contents, headings) {
            #expect(sections[row.id].source.hasPrefix(heading + "\n"))
        }
    }

    @Test func aWrappedLinkKeepsItsSpace() {
        let sections = ReaderSections.split(["> [The Rust\n> Book][book]\n"])
        #expect(sections[0].markdown.contains("[The Rust Book][book]"))
    }

    /// The Reader's roles are looked up by id and trap when the theme renames one: reading each finds that here.
    @Test func readerRolesExist() {
        let roles: [Role] = [
            .inset, .inkFaint, .brand, .good, .warn, .info, .line, .dimBar, .chart1, .chart3, .chart4,
        ]
        #expect(Set(roles.map(\.id)).count == roles.count)
    }

    /// A line starting with `#` inside a fence is code, not a heading.
    @Test func aFenceKeepsItsHashLines() {
        let sections = ReaderSections.split(["## A\n\n```rust,ignore\n# fn main() {}\n```\n"])
        #expect(sections.count == 1)
        #expect(sections[0].markdown.contains("```rust\n# fn main() {}"))
    }
}
