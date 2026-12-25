import LabKit
import SwiftUI
import Textual

/// R1, R2 and R4: one section as Textual renders it, in the lab's colors; selection spans its blocks.
struct SectionText: View {
    let markdown: String
    /// A piece of a section, already parsed; `markdown` is then only its identity.
    var parsed: AttributedString?
    /// The piece holds the current match, so inline code paints no background over the mark.
    var marking = false
    @Environment(\.labTheme) private var theme

    private var text: StructuredText {
        if let parsed {
            StructuredText(markdown, parser: ParsedText(value: parsed))
        } else {
            StructuredText(markdown: markdown)
        }
    }

    var body: some View {
        text
            .textual.headingStyle(LabHeadingStyle())
            .textual.codeBlockStyle(LabCodeBlockStyle())
            .textual.blockQuoteStyle(LabBlockQuoteStyle())
            .textual.highlighterTheme(.basalt(theme))
            .textual.inlineStyle(.basalt(theme, marking: marking))
            .textual.textSelection(.enabled)
            .font(.system(size: BasaltTokens.textBaseSize))
            .foregroundStyle(theme.color(.ink))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Hands Textual a piece of a parsed section.
private struct ParsedText: MarkupParser {
    let value: AttributedString

    func attributedString(for _: String) -> AttributedString { value }
}

/// The default heading, told to VoiceOver as a heading of its level.
private struct LabHeadingStyle: StructuredText.HeadingStyle {
    private static let levels: [AccessibilityHeadingLevel] = [.h1, .h2, .h3, .h4, .h5, .h6]

    func makeBody(configuration: Configuration) -> some View {
        (.default as StructuredText.DefaultHeadingStyle).makeBody(configuration: configuration)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(Self.levels[min(max(configuration.headingLevel, 1), 6) - 1])
    }
}

private struct LabCodeBlockStyle: StructuredText.CodeBlockStyle {
    @Environment(\.labTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        Overflow {
            configuration.label
                // Textual highlights again only for a new text environment, so a new theme builds the code anew. Its
                // size stays, which matters in a list cell: a whole section rebuilt there left a blank gap.
                .id("\(theme.dark) \(theme.contrast) \(theme.accent)")
                .textual.lineSpacing(.fontScaled(0.3))
                .textual.fontScale(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .monospaced()
                .padding(BasaltTokens.rhythm1)
        }
        .background(theme.color(.inset))
        .clipShape(RoundedRectangle(cornerRadius: BasaltTokens.radiusInset, style: .continuous))
        .textual.blockSpacing(.fontScaled(top: 0.8, bottom: 0.8))
    }
}

private struct LabBlockQuoteStyle: StructuredText.BlockQuoteStyle {
    @Environment(\.labTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(theme.color(.inkMuted))
            .padding(.leading, BasaltTokens.rhythm1)
            .overlay(alignment: .leading) {
                theme.color(.dimBar).frame(width: 3)
            }
    }
}

/// The roles the Reader paints with and the theme names no constant for.
extension Role {
    static let inset = listed("surface.inset")
    static let inkFaint = listed("ink.ink-faint")
    static let brand = listed("brand.brand")
    static let good = listed("status.good")
    static let warn = listed("status.warn")
    static let info = listed("status.info")
    static let line = listed("viz.line")
    static let dimBar = listed("viz.dim-bar")
    static let chart1 = listed("viz.chart-1")
    static let chart3 = listed("viz.chart-3")
    static let chart4 = listed("viz.chart-4")

    private static func listed(_ id: String) -> Role {
        guard let role = all.first(where: { $0.id == id }) else { preconditionFailure("no token role \(id)") }
        return role
    }
}

extension LabTheme {
    fileprivate func dynamic(_ role: Role) -> DynamicColor {
        DynamicColor(color(role))
    }
}

extension InlineStyle {
    fileprivate static func basalt(_ theme: LabTheme, marking: Bool) -> InlineStyle {
        let plain =
            marking
            ? InlineStyle().code(.monospaced, .fontScale(0.9))
            : InlineStyle().code(.monospaced, .fontScale(0.9), .backgroundColor(theme.dynamic(.inset)))
        return
            plain
            .emphasis(.italic)
            .strong(.fontWeight(.semibold))
            .strikethrough(.strikethroughStyle(.single))
            .link(.foregroundColor(theme.dynamic(.brand)))
    }
}

extension StructuredText.HighlighterTheme {
    fileprivate static func basalt(_ theme: LabTheme) -> Self {
        func color(_ role: Role) -> AnyTextProperty {
            AnyTextProperty(.foregroundColor(theme.dynamic(role)))
        }
        let keyword = color(.chart3)
        let string = color(.good)
        let number = color(.warn)
        let name = color(.info)
        let type = color(.chart4)
        let comment = color(.inkFaint)
        return Self(
            foregroundColor: theme.dynamic(.ink),
            backgroundColor: theme.dynamic(.inset),
            tokenProperties: [
                .keyword: keyword, .boolean: number, .number: number, .constant: number,
                .string: string, .char: string, .regex: string,
                .function: name, .functionName: name, .functionDefinition: name,
                .className: type, .builtin: type, .namespace: type,
                .comment: comment, .blockComment: comment, .docComment: comment,
            ])
    }
}
