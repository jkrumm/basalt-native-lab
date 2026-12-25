import LabKit
import SwiftUI

/// What the Reader lists: a section, or a piece of the one that holds the current match.
struct ReaderRow: Identifiable {
    enum Part {
        case section(ReaderSection)
        case text(AttributedString)
        case marked(ReaderMark)
    }

    let id: String
    let part: Part

    static func list(_ sections: [ReaderSection], mark: ReaderMark?) -> [ReaderRow] {
        sections.flatMap { section -> [ReaderRow] in
            guard let mark, mark.hit.section == section.id else {
                return [ReaderRow(id: section.anchor, part: .section(section))]
            }
            var rows: [ReaderRow] = []
            if let before = mark.before { rows.append(ReaderRow(id: section.anchor, part: .text(before))) }
            rows.append(ReaderRow(id: mark.anchor, part: .marked(mark)))
            if let after = mark.after { rows.append(ReaderRow(id: "\(section.anchor)-after", part: .text(after))) }
            return rows
        }
    }
}

/// One row as drawn.
struct ReaderRowView: View {
    let row: ReaderRow
    @Environment(\.labTheme) private var theme

    var body: some View {
        switch row.part {
        case .section(let section):
            SectionText(markdown: section.markdown)
        case .text(let text):
            SectionText(markdown: String(text.characters), parsed: text)
                // Textual parses again only for a new markup string.
                .id(String(text.characters))
        case .marked(let mark):
            if mark.isCode {
                // Wraps, so a match far along a line is in sight.
                Text(highlighted(mark))
                    .font(.system(size: BasaltTokens.textBaseSize * 0.85, design: .monospaced))
                    .foregroundStyle(theme.color(.ink))
                    .textSelection(.enabled)
                    .padding(BasaltTokens.rhythm1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.color(.inset))
                    .clipShape(RoundedRectangle(cornerRadius: BasaltTokens.radiusInset, style: .continuous))
            } else {
                SectionText(markdown: String(mark.block.characters), parsed: highlighted(mark), marking: true)
                    .id("\(mark.hit) \(theme.dark) \(theme.contrast)")
            }
        }
    }

    private func highlighted(_ mark: ReaderMark) -> AttributedString {
        var text = mark.block
        text[mark.match].backgroundColor = theme.color(.warn).opacity(0.45)
        return text
    }
}
