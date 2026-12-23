/// A key with its modifiers, as `cmd+shift+k`. Codes are the ANSI positions; the character travels with the event, so a
/// host on another keyboard layout still types what the scenario says. A cmd or ctrl chord is the exception
/// (`Input.key`): it takes the current layout's key.
public struct KeyCombo: Equatable, Sendable {
    public enum Modifier: String, CaseIterable, Sendable { case cmd, shift, alt, ctrl }

    public let code: UInt16
    public let modifiers: Set<Modifier>
    /// The character to attach; nil for a key that has none (arrows, return).
    public let character: Character?

    public init(_ text: String) throws {
        var parts = text.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        let name = parts.removeLast()
        var found: Set<Modifier> = []
        for part in parts {
            guard let m = Modifier(rawValue: part), found.insert(m).inserted else { throw LabError.usage("key \(text): \(part) is no modifier or appears twice") }
        }
        modifiers = found
        if let code = Self.named[name] {
            self.code = code
            character = nil
        } else if name.count == 1, let c = name.first, let code = Self.ansi[c] {
            self.code = code
            character = c
        } else {
            throw LabError.usage("key \(text): unknown key \(name)")
        }
    }

    /// The key that types one character.
    public init(typing c: Character) {
        let lower = Character(c.lowercased())
        code = c == " " ? 49 : Self.ansi[lower] ?? 0
        modifiers = c.isUppercase ? [.shift] : []
        character = c
    }

    static let named: [String: UInt16] = [
        "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
    ]

    static let ansi: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14,
        "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27,
        "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41,
        "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
    ]
}
