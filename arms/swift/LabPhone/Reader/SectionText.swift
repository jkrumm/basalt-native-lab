import LabKit
import SwiftUI
import Textual

/// R1, R2 and R4: one section as Textual renders it, in the token colors, which follow the appearance by themselves;
/// selection spans its blocks.
struct SectionText: View {
    let markdown: String

    var body: some View {
        StructuredText(markdown: markdown)
            .textual.headingStyle(LabHeadingStyle())
            .textual.codeBlockStyle(LabCodeBlockStyle())
            .textual.blockQuoteStyle(LabBlockQuoteStyle())
            .textual.highlighterTheme(.basalt)
            .textual.inlineStyle(.basalt)
            .textual.textSelection(.enabled)
            .font(.system(size: BasaltTokens.textBaseSize))
            .foregroundStyle(Color(uiColor: BasaltTokens.Ink.ink))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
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
    func makeBody(configuration: Configuration) -> some View {
        Overflow {
            configuration.label
                .textual.lineSpacing(.fontScaled(0.3))
                .textual.fontScale(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .monospaced()
                .padding(BasaltTokens.rhythm1)
        }
        .background(Color(uiColor: BasaltTokens.Surface.inset))
        .clipShape(RoundedRectangle(cornerRadius: BasaltTokens.radiusInset, style: .continuous))
        .textual.blockSpacing(.fontScaled(top: 0.8, bottom: 0.8))
    }
}

private struct LabBlockQuoteStyle: StructuredText.BlockQuoteStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(uiColor: BasaltTokens.Ink.inkMuted))
            .padding(.leading, BasaltTokens.rhythm1)
            .overlay(alignment: .leading) {
                Color(uiColor: BasaltTokens.Viz.dimBar).frame(width: 3)
            }
    }
}

private func dynamic(_ color: UIColor) -> DynamicColor {
    DynamicColor(Color(uiColor: color))
}

extension InlineStyle {
    fileprivate static var basalt: InlineStyle {
        InlineStyle()
            .code(.monospaced, .fontScale(0.9), .backgroundColor(dynamic(BasaltTokens.Surface.inset)))
            .emphasis(.italic)
            .strong(.fontWeight(.semibold))
            .strikethrough(.strikethroughStyle(.single))
            .link(.foregroundColor(dynamic(BasaltTokens.Brand.brand)))
    }
}

extension StructuredText.HighlighterTheme {
    fileprivate static var basalt: Self {
        func color(_ token: UIColor) -> AnyTextProperty {
            AnyTextProperty(.foregroundColor(dynamic(token)))
        }
        let keyword = color(BasaltTokens.Viz.chart3)
        let string = color(BasaltTokens.Status.good)
        let number = color(BasaltTokens.Status.warn)
        let name = color(BasaltTokens.Status.info)
        let type = color(BasaltTokens.Viz.chart4)
        let comment = color(BasaltTokens.Ink.inkFaint)
        return Self(
            foregroundColor: dynamic(BasaltTokens.Ink.ink),
            backgroundColor: dynamic(BasaltTokens.Surface.inset),
            tokenProperties: [
                .keyword: keyword, .boolean: number, .number: number, .constant: number,
                .string: string, .char: string, .regex: string,
                .function: name, .functionName: name, .functionDefinition: name,
                .className: type, .builtin: type, .namespace: type,
                .comment: comment, .blockComment: comment, .docComment: comment,
            ])
    }
}
