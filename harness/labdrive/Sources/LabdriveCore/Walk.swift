/// One step of `labdrive walk`: a hand walk of a lab app, for what a scenario cannot express (a context menu, the menu bar).
public enum Walk: Equatable, Sendable {
    case tree, menu
    case click(x: Double, y: Double, right: Bool, count: Int)
    case key([KeyCombo])
    case type(String)
    case drag(fromX: Double, fromY: Double, toX: Double, toY: Double)
    case scroll(x: Double, y: Double, points: Int)

    /// Only the lab's own apps, and the Notification Center that shows their notifications: the grants of labdrive.app
    /// are for nothing else.
    public static func allows(_ bundleID: String) -> Bool {
        bundleID.hasPrefix("com.jkrumm.basaltlab.") || bundleID == notificationCenter
    }

    public static let notificationCenter = "com.apple.notificationcenterui"

    /// The words after the bundle id. Points are global screen points, as `tree` prints them.
    public init(_ words: [String], right: Bool = false, count: Int = 1) throws {
        guard let verb = words.first else { throw LabError.usage("walk needs a step: tree, menu, click, key, type, drag or scroll") }
        let rest = Array(words.dropFirst())
        func numbers(_ n: Int) throws -> [Double] {
            let found = rest.compactMap(Double.init)
            guard rest.count == n, found.count == n else { throw LabError.usage("walk \(verb) takes \(n) numbers") }
            return found
        }
        if verb != "click", right || count != 1 { throw LabError.usage("--right and --count belong to click") }
        switch verb {
        case "tree", "menu":
            guard rest.isEmpty else { throw LabError.usage("walk \(verb) takes nothing more") }
            self = verb == "tree" ? .tree : .menu
        case "click":
            let at = try numbers(2)
            guard (1...3).contains(count) else { throw LabError.usage("--count is 1 to 3") }
            self = .click(x: at[0], y: at[1], right: right, count: count)
        case "key":
            guard !rest.isEmpty else { throw LabError.usage("walk key takes the keys, as cmd+k") }
            self = .key(try rest.map { try KeyCombo($0) })
        case "type":
            guard rest.count == 1 else { throw LabError.usage("walk type takes one text") }
            self = .type(rest[0])
        case "drag":
            let p = try numbers(4)
            self = .drag(fromX: p[0], fromY: p[1], toX: p[2], toY: p[3])
        case "scroll":
            let p = try numbers(3)
            self = .scroll(x: p[0], y: p[1], points: Int(p[2]))
        default:
            throw LabError.usage("unknown walk step \(verb)")
        }
    }
}
