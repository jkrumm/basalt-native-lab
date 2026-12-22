import AppKit
import LabKit
import Observation
import SwiftUI

/// T1 to T5: the five choices, stored in UserDefaults and applied live at the root (`themed(_:)`).
@Observable
final class ThemeSettings {
    enum Scheme: String, CaseIterable { case light, dark, system }
    enum Contrast: String, CaseIterable { case on, off, system }
    enum Glass: String, CaseIterable { case on, solid }
    enum Density: String, CaseIterable { case compact, regular }

    /// The default accent is the token set's own brand; the others are the shipped presets.
    static let defaultAccent = "blue"
    static let accents = [defaultAccent] + BasaltTokens.accents.map(\.id)

    var scheme: Scheme { didSet { defaults.set(scheme.rawValue, forKey: Key.scheme) } }
    var contrast: Contrast { didSet { defaults.set(contrast.rawValue, forKey: Key.contrast) } }
    var accent: String { didSet { defaults.set(accent, forKey: Key.accent) } }
    var glass: Glass { didSet { defaults.set(glass.rawValue, forKey: Key.glass) } }
    var density: Density { didSet { defaults.set(density.rawValue, forKey: Key.density) } }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let scheme = "theme.scheme"
        static let contrast = "theme.contrast"
        static let accent = "theme.accent"
        static let glass = "theme.glass"
        static let density = "theme.density"
        static let all = [scheme, contrast, accent, glass, density]
    }

    /// `reset` (`--lab-reset`) forgets the stored choices, so a measured run starts from the same theme.
    init(defaults: UserDefaults = .standard, reset: Bool = false) {
        self.defaults = defaults
        if reset { Key.all.forEach(defaults.removeObject(forKey:)) }
        scheme = Self.stored(Key.scheme, in: defaults) ?? .system
        contrast = Self.stored(Key.contrast, in: defaults) ?? .system
        accent =
            defaults.string(forKey: Key.accent).flatMap { Self.accents.contains($0) ? $0 : nil }
            ?? Self.defaultAccent
        glass = Self.stored(Key.glass, in: defaults) ?? .on
        density = Self.stored(Key.density, in: defaults) ?? .regular
    }

    private static func stored<T: RawRepresentable<String>>(_ key: String, in defaults: UserDefaults) -> T? {
        guard let raw = defaults.string(forKey: key) else { return nil }
        return T(rawValue: raw)
    }

    /// The scheme on show: the chosen one, else the system's.
    var isDark: Bool {
        switch scheme {
        case .light: false
        case .dark: true
        case .system: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
    }

    func toggleScheme() {
        scheme = isDark ? .light : .dark
    }

    func cycleContrast() {
        contrast = Self.next(contrast)
    }

    func nextAccent() {
        let index = Self.accents.firstIndex(of: accent) ?? 0
        accent = Self.accents[(index + 1) % Self.accents.count]
    }

    func toggleGlass() {
        glass = Self.next(glass)
    }

    func cycleDensity() {
        density = Self.next(density)
    }

    private static func next<T: CaseIterable & Equatable>(_ value: T) -> T {
        let all = Array(T.allCases)
        return all[((all.firstIndex(of: value) ?? 0) + 1) % all.count]
    }
}
