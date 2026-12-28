/// The refresh the Mac lanes measure at (PROTOCOL.md section 4). A panel set to less draws every arm on the same coarse
/// grid, and no number says so.
public enum Refresh {
    public static let hz = 120.0

    /// A display mode: the picture it shows and how often.
    public struct Mode: Equatable, Sendable {
        public let width, height, pixelWidth, pixelHeight: Int
        public let hz: Double

        public init(width: Int, height: Int, pixelWidth: Int, pixelHeight: Int, hz: Double) {
            (self.width, self.height, self.pixelWidth, self.pixelHeight, self.hz) = (width, height, pixelWidth, pixelHeight, hz)
        }

        fileprivate var picture: [Int] { [width, height, pixelWidth, pixelHeight] }
    }

    public static func allows(_ rate: Double) -> Bool { abs(rate - hz) < 1 }

    /// A macOS guest's display runs at 60 Hz and has no other mode. There the verbs that look go on at that refresh, and
    /// none of their frame figures counts; a verb that measures (`campaign`, `selftest`) still wants the lanes' refresh.
    public static func holds(_ verb: String, guest: Bool) -> Bool { !(guest && (verb == "run" || verb == "snap")) }

    /// The mode to switch to: the same picture at the lanes' refresh, or nil when the display has none.
    public static func pick(current: Mode, from modes: [Mode]) -> Int? {
        modes.firstIndex { $0.picture == current.picture && allows($0.hz) }
    }
}
