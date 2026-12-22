import LabKit
import SwiftUI

/// The Theme screen: the five settings (T1 to T5) in a floating panel over the preview (T6).
struct ThemeView: View {
    let model: AppModel
    @Environment(\.labTheme) private var theme

    var body: some View {
        RolePreview()
            .safeAreaInset(edge: .top) {
                GlassEffectContainer {
                    controls
                        .padding(theme.spacing)
                        .floatingSurface()
                }
                .padding(theme.spacing)
            }
            .background(theme.color(.canvas))
    }

    private var controls: some View {
        Grid(alignment: .leading, horizontalSpacing: theme.spacing, verticalSpacing: theme.spacing) {
            row("Scheme", \.scheme)
            row("Contrast", \.contrast)
            GridRow {
                Text("Accent")
                accents
            }
            row("Glass", \.glass)
            row("Density", \.density)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row<Value: CaseIterable & Hashable & RawRepresentable<String>>(
        _ title: String, _ setting: ReferenceWritableKeyPath<ThemeSettings, Value>
    ) -> some View where Value.AllCases: RandomAccessCollection {
        GridRow {
            Text(title)
            Picker(title, selection: binding(setting)) {
                ForEach(Value.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
        }
    }

    private var accents: some View {
        HStack(spacing: theme.spacing) {
            ForEach(ThemeSettings.accents, id: \.self) { accent in
                let selected = model.theme.accent == accent
                Button {
                    model.react { model.theme.accent = accent }
                } label: {
                    Circle()
                        .fill(swatch(accent))
                        .frame(width: BasaltTokens.sizeHit, height: BasaltTokens.sizeHit)
                        .overlay { Circle().strokeBorder(theme.color(.ink), lineWidth: selected ? 2 : 0) }
                }
                .buttonStyle(.plain)
                .help(accent.capitalized)
                .accessibilityLabel("Accent \(accent)")
                .accessibilityValue(selected ? "selected" : "not selected")
            }
        }
    }

    private func swatch(_ accent: String) -> Color {
        var preset = theme
        preset.accent = accent
        return preset.color(.brandFill)
    }

    /// A change is an input's reaction, so it goes through the port's `react`.
    private func binding<Value>(_ setting: ReferenceWritableKeyPath<ThemeSettings, Value>) -> Binding<Value> {
        Binding {
            model.theme[keyPath: setting]
        } set: { value in
            model.react { model.theme[keyPath: setting] = value }
        }
    }
}
