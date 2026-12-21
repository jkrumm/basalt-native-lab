/// A rectangle in fractions of the arm's window, origin top left. A point has no size.
public struct Region: Equatable, Sendable {
    public let x, y, w, h: Double

    /// `[x, y]` or `[x, y, w, h]`, every edge inside the window.
    public init(_ v: [Double]) throws {
        guard v.count == 2 || v.count == 4 else { throw LabError.usage("a target is [x, y] or [x, y, w, h]") }
        x = v[0]
        y = v[1]
        w = v.count == 4 ? v[2] : 0
        h = v.count == 4 ? v[3] : 0
        guard v.allSatisfy({ (0...1).contains($0) }), x + w <= 1.000_001, y + h <= 1.000_001 else {
            throw LabError.usage("target \(v) leaves the window: fractions of its width and height, 0 to 1")
        }
        guard v.count == 2 || (w > 0 && h > 0) else { throw LabError.usage("target \(v) has no size") }
    }

    public static let window = try! Region([0, 0, 1, 1])   // constants inside the bounds checked above

    public var center: (x: Double, y: Double) { (x + w / 2, y + h / 2) }
    public var isPoint: Bool { w == 0 }
}

/// The names a scenario may use and an arm may place. The table in spec/arm-toml.md says what each one is.
public enum TargetName {
    public static let all: Set<String> = [
        "nav.photos", "nav.board", "nav.reader", "nav.theme",
        "photos.grid", "photos.cell",
        "viewer.image", "viewer.filmstrip.start", "viewer.filmstrip.end",
        "board.card", "board.column2",
        "reader.body", "reader.paragraph.start", "reader.paragraph.end",
        "theme.scheme.light", "theme.scheme.dark", "theme.contrast.on", "theme.contrast.off",
        "theme.accent.1", "theme.accent.2", "theme.glass.on", "theme.glass.solid",
    ]
}

/// Where an op points: a name the arm file places, or a fixed fraction of the window.
public enum Location: Equatable, Sendable {
    case named(String)
    case fixed(Region)
}
