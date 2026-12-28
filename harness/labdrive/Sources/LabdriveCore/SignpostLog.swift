import Foundation

/// An arm's signposts as the arm itself writes them: the file `LAB_SIGNPOSTS` names, one
/// `{"signpost":<name>,"t":<ms of mach_continuous_time>}` line each, one file per launch. The live signpost stream would
/// need an administrator for the whole night, and each line carries its own time, so reading late costs waiting, not accuracy.
public struct SignpostLog {
    public static let variable = "LAB_SIGNPOSTS"

    public let url: URL
    public init(url: URL) { self.url = url }

    public var environment: [String: String] { [Self.variable: url.path] }

    private struct Line: Decodable {
        let signpost: String
        let t: Double
    }

    /// An empty file for the next launch: an arm appends to it.
    public func reset() throws {
        try Data().write(to: url)
    }

    private func lines() throws -> [Line] {
        let text: String
        do { text = try String(contentsOf: url, encoding: .utf8) } catch { throw LabError.failed("cannot read the arm's signposts: \(error.localizedDescription)") }
        // The last line may still be on its way: it has no newline yet.
        return text.split(separator: "\n", omittingEmptySubsequences: false).dropLast().compactMap { try? JSONDecoder().decode(Line.self, from: Data($0.utf8)) }
    }

    /// The times of every `name`, in the order written.
    public func times(_ name: String) throws -> [Double] {
        try lines().filter { $0.signpost == name }.map(\.t)
    }

    /// The time of the first `name` at or after `after` (a line's time is rounded to 0.1 ms), or nil after waiting `ms`.
    public func wait(_ name: String, after: Double, ms: Double) throws -> Double? {
        let deadline = Date().addingTimeInterval(ms / 1000)
        while true {
            if let hit = try times(name).first(where: { $0 >= after - 0.05 }) { return hit }
            guard Date() < deadline else { return nil }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }

    /// How many `name` carry a time between `from` and `to`.
    public func count(_ name: String, from: Double, to: Double) throws -> Int {
        try times(name).filter { (from...to).contains($0) }.count
    }

    /// What the arm wrote so far, for the message of a wait that ran out.
    public func report() -> String {
        do {
            let names = try lines().map(\.signpost)
            return "signposts of the arm: \(names.isEmpty ? "none" : names.joined(separator: " "))"
        } catch { return "\(error)" }
    }
}
