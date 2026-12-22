import LabKit
import SwiftUI

/// T6: a swatch per colour role with its name, and the type scale as samples.
struct RolePreview: View {
    @Environment(\.labTheme) private var theme

    private struct TextStyle: Identifiable {
        let id: String
        let size: CGFloat
        let lineHeight: CGFloat
    }

    private static let type = [
        TextStyle(id: "micro", size: BasaltTokens.textMicroSize, lineHeight: BasaltTokens.textMicroLineHeight),
        TextStyle(id: "xs", size: BasaltTokens.textXsSize, lineHeight: BasaltTokens.textXsLineHeight),
        TextStyle(id: "sm", size: BasaltTokens.textSmSize, lineHeight: BasaltTokens.textSmLineHeight),
        TextStyle(id: "md", size: BasaltTokens.textMdSize, lineHeight: BasaltTokens.textMdLineHeight),
        TextStyle(id: "base", size: BasaltTokens.textBaseSize, lineHeight: BasaltTokens.textBaseLineHeight),
        TextStyle(id: "lg", size: BasaltTokens.textLgSize, lineHeight: BasaltTokens.textLgLineHeight),
        TextStyle(
            id: "display", size: BasaltTokens.textDisplaySize,
            lineHeight: BasaltTokens.textDisplaySize * BasaltTokens.textDisplayLineHeight),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BasaltTokens.rhythm2) {
                section("Roles") {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 180), alignment: .leading)], spacing: theme.spacing
                    ) {
                        ForEach(Role.all) { swatch($0) }
                    }
                }
                section("Type scale") {
                    ForEach(Self.type) { style in
                        Text("\(style.id), \(Int(style.size)) pt")
                            .font(.system(size: style.size))
                            .frame(minHeight: style.lineHeight)
                    }
                }
            }
            .padding(theme.spacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.color(.ink))
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func swatch(_ role: Role) -> some View {
        HStack(spacing: BasaltTokens.space * 2) {
            RoundedRectangle(cornerRadius: BasaltTokens.radiusChip)
                .fill(theme.color(role))
                .strokeBorder(theme.color(.inkMuted).opacity(0.3))
                .frame(width: BasaltTokens.sizeHit, height: BasaltTokens.sizeHit)
                .accessibilityHidden(true)
            Text(role.id).font(.system(size: BasaltTokens.textXsSize))
        }
    }
}
