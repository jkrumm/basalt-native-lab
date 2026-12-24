import LabKit
import Testing
import UIKit

@testable import LabPhone

@MainActor
struct ThemeTests {
    @Test func themeSettingsPersist() throws {
        let suite = "lab.theme.tests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.removePersistentDomain(forName: suite)

        let fresh = ThemeSettings(defaults: defaults)
        #expect(fresh.scheme == .system)
        #expect(fresh.contrast == .system)
        #expect(fresh.accent == ThemeSettings.defaultAccent)
        #expect(fresh.glass == .on)
        #expect(fresh.density == .regular)

        fresh.scheme = .dark
        fresh.contrast = .on
        fresh.accent = "rose"
        fresh.glass = .solid
        fresh.density = .compact
        let stored = ThemeSettings(defaults: defaults)
        #expect(stored.scheme == .dark)
        #expect(stored.contrast == .on)
        #expect(stored.accent == "rose")
        #expect(stored.glass == .solid)
        #expect(stored.density == .compact)

        #expect(ThemeSettings(defaults: defaults, reset: true).scheme == .system)
    }

    /// Every role in every scheme, contrast and accent is the colour the token export states (`themes.json`).
    @Test func rolesResolveForEveryMode() throws {
        struct File: Decodable {
            struct Set: Decodable {
                let id: String
                let roles: [String: String]
            }
            let sets: [Set]
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../..")
        let data = try Data(contentsOf: repo.appending(path: "tokens/out/themes.json").standardizedFileURL)
        let sets = try JSONDecoder().decode(File.self, from: data).sets
        #expect(sets.count == 4)

        for set in sets {
            let own = set.roles.keys.filter { !$0.hasPrefix("accent.") }
            #expect(Swift.Set(Role.all.map(\.id)) == Swift.Set(own))
            for accent in ThemeSettings.accents {
                let theme = LabTheme(
                    dark: set.id.hasPrefix("dark"), contrast: set.id.hasSuffix("contrast"), accent: accent)
                for role in Role.all {
                    let override = role.accentKey.flatMap { set.roles["accent.\(accent).\($0)"] }
                    let expected = try #require(override ?? set.roles[role.id])
                    #expect(hex(theme.resolve(role)) == expected.lowercased(), "\(set.id) \(accent) \(role.id)")
                }
            }
        }
    }

    private func hex(_ color: UIColor) -> String {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        #expect(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        let parts = [red, green, blue]
        return "#" + parts.map { String(format: "%02x", Int(($0 * 255).rounded())) }.joined()
    }
}
