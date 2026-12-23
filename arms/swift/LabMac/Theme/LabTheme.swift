import AppKit
import LabKit
import SwiftUI

/// The theme on show, read by every view through `\.labTheme`. Colour roles resolve against this value, not against the
/// OS trait alone, so the scheme and contrast overrides reach them (T1, T2, T3).
struct LabTheme: Equatable {
    var dark = false
    var contrast = false
    var accent = ThemeSettings.defaultAccent
    var glass = ThemeSettings.Glass.on
    var density = ThemeSettings.Density.regular

    func color(_ role: Role) -> Color {
        Color(nsColor: resolve(role))
    }

    func resolve(_ role: Role) -> NSColor {
        let preset = role.accentKey.flatMap { BasaltTokens.accent(accent)?.roles[$0] }
        let token = preset ?? role.token
        var resolved = token
        appearance.performAsCurrentDrawingAppearance { resolved = token.usingColorSpace(.sRGB) ?? token }
        return resolved
    }

    /// The appearance of this scheme and contrast, for the tokens' providers to match. `NSAppearance(named:)` folds the
    /// increased-contrast names into the plain ones. `init(appearanceNamed:bundle:)` keeps them, but returns nil for an
    /// app's main bundle, so it gets a system directory that holds no appearance files. `rolesResolveForEveryMode` guards it.
    private var appearance: NSAppearance {
        let name: NSAppearance.Name =
            switch (dark, contrast) {
            case (false, false): .aqua
            case (true, false): .darkAqua
            case (false, true): .accessibilityHighContrastAqua
            case (true, true): .accessibilityHighContrastDarkAqua
            }
        let bare = Bundle(path: "/usr/bin")
        guard let appearance = NSAppearance(appearanceNamed: name, bundle: bare) else {
            preconditionFailure("no appearance \(name.rawValue)")
        }
        return appearance
    }

    /// T5.
    var controlSize: ControlSize { density == .compact ? .small : .regular }
    var rowHeight: CGFloat { density == .compact ? BasaltTokens.sizeCtlH : BasaltTokens.sizeRowH }
    var spacing: CGFloat { density == .compact ? BasaltTokens.space * 2 : BasaltTokens.rhythm1 }
}

/// One colour role of the token set. `accentKey` is the role's name inside an accent preset, when presets override it.
struct Role: Identifiable {
    let id: String
    let token: NSColor
    var accentKey: String?

    static let canvas = Role(id: "surface.canvas", token: BasaltTokens.Surface.canvas)
    static let card = Role(id: "surface.card", token: BasaltTokens.Surface.card)
    static let raised = Role(id: "surface.raised", token: BasaltTokens.Surface.raised)
    static let ink = Role(id: "ink.ink", token: BasaltTokens.Ink.ink)
    static let inkMuted = Role(id: "ink.ink-muted", token: BasaltTokens.Ink.inkMuted)
    static let brandFill = Role(id: "brand.brand-fill", token: BasaltTokens.Brand.brandFill, accentKey: "brand-fill")

    /// Every role of the set, in the token file's order.
    static let all: [Role] = [
        canvas,
        Role(id: "surface.inset", token: BasaltTokens.Surface.inset),
        Role(id: "surface.field", token: BasaltTokens.Surface.field),
        card,
        Role(id: "surface.card-face", token: BasaltTokens.Surface.cardFace),
        raised,
        Role(id: "surface.segment", token: BasaltTokens.Surface.segment),
        ink,
        inkMuted,
        Role(id: "ink.ink-faint", token: BasaltTokens.Ink.inkFaint),
        Role(id: "brand.brand", token: BasaltTokens.Brand.brand, accentKey: "brand"),
        brandFill,
        Role(id: "brand.on-brand", token: BasaltTokens.Brand.onBrand),
        Role(id: "status.good", token: BasaltTokens.Status.good),
        Role(id: "status.warn", token: BasaltTokens.Status.warn),
        Role(id: "status.bad", token: BasaltTokens.Status.bad),
        Role(id: "status.info", token: BasaltTokens.Status.info, accentKey: "info"),
        Role(id: "viz.line", token: BasaltTokens.Viz.line),
        Role(id: "viz.dim-bar", token: BasaltTokens.Viz.dimBar),
        Role(id: "viz.chart-1", token: BasaltTokens.Viz.chart1, accentKey: "chart-1"),
        Role(id: "viz.chart-2", token: BasaltTokens.Viz.chart2, accentKey: "chart-2"),
        Role(id: "viz.chart-3", token: BasaltTokens.Viz.chart3, accentKey: "chart-3"),
        Role(id: "viz.chart-4", token: BasaltTokens.Viz.chart4, accentKey: "chart-4"),
        Role(id: "viz.chart-5", token: BasaltTokens.Viz.chart5, accentKey: "chart-5"),
        Role(id: "viz.seq-1", token: BasaltTokens.Viz.seq1, accentKey: "seq-1"),
        Role(id: "viz.seq-2", token: BasaltTokens.Viz.seq2, accentKey: "seq-2"),
        Role(id: "viz.seq-3", token: BasaltTokens.Viz.seq3, accentKey: "seq-3"),
        Role(id: "viz.seq-4", token: BasaltTokens.Viz.seq4, accentKey: "seq-4"),
        Role(id: "viz.seq-5", token: BasaltTokens.Viz.seq5, accentKey: "seq-5"),
    ]
}

extension EnvironmentValues {
    @Entry var labTheme = LabTheme()
}

extension View {
    /// Applies the settings to everything under the root: the scheme, the theme value, the accent tint, the density and
    /// the toolbar's material.
    func themed(_ settings: ThemeSettings) -> some View {
        modifier(ThemeResolver(settings: settings))
            .preferredColorScheme(settings.scheme == .system ? nil : settings.scheme == .dark ? .dark : .light)
    }

    /// T4 for a floating control: Liquid Glass, or the raised surface when glass is solid.
    func floatingSurface() -> some View {
        modifier(FloatingSurface())
    }
}

private struct ThemeResolver: ViewModifier {
    let settings: ThemeSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast

    func body(content: Content) -> some View {
        let theme = LabTheme(
            dark: settings.scheme == .system ? colorScheme == .dark : settings.scheme == .dark,
            contrast: settings.contrast == .system ? systemContrast == .increased : settings.contrast == .on,
            accent: settings.accent, glass: settings.glass, density: settings.density)
        let solid = theme.glass == .solid
        let themed =
            content
            .environment(\.labTheme, theme)
            .environment(\.defaultMinListRowHeight, theme.rowHeight)
            .controlSize(theme.controlSize)
            .tint(theme.color(.brandFill))
        // SH8: with glass on, the toolbar keeps the system's own background, so nothing of ours is set on it.
        if solid {
            themed
                .toolbarBackground(theme.color(.canvas), for: .windowToolbar)
                .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
        } else {
            themed
        }
    }
}

private struct FloatingSurface: ViewModifier {
    @Environment(\.labTheme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: BasaltTokens.radiusCard)
        content
            .background(theme.glass == .solid ? theme.color(.raised) : .clear, in: shape)
            .glassEffect(theme.glass == .solid ? .identity : .regular, in: shape)
    }
}

/// T4 for the sidebar's list: the system's glass, or the canvas surface when glass is solid.
struct SidebarMaterial: ViewModifier {
    @Environment(\.labTheme) private var theme

    func body(content: Content) -> some View {
        // SH8: the sidebar keeps the system's glass unless glass is solid.
        if theme.glass == .solid {
            content
                .scrollContentBackground(.hidden)
                .background(theme.color(.canvas))
        } else {
            content
        }
    }
}
