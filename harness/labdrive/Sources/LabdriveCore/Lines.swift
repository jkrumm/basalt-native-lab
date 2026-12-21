import Foundation

/// A signpost of the port, as `log stream --style ndjson` prints it.
public struct Signpost: Equatable, Sendable {
    public let name: String
    public let pid: Int32
    /// mach_continuous_time ticks.
    public let ticks: UInt64

    public static let subsystem = "com.jkrumm.basaltlab"

    /// Nil for a line that is no signpost (the stream's header, a lost-events note).
    public init?(line: String) {
        guard line.hasPrefix("{"), let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let name = o["signpostName"] as? String, let pid = o["processID"] as? NSNumber, let ticks = o["machTimestamp"] as? NSNumber
        else { return nil }
        self.name = name
        self.pid = pid.int32Value
        self.ticks = ticks.uint64Value
    }

    public init(name: String, pid: Int32, ticks: UInt64) {
        self.name = name
        self.pid = pid
        self.ticks = ticks
    }
}

/// What `sampler watch` saw between two times.
public struct Usage: Equatable, Sendable {
    /// Footprint of the family at the end of the window, MiB.
    public let footprintMiB: Double
    /// Highest footprint since the watch began, MiB.
    public let peakMiB: Double
    /// CPU over the window, percent of one core.
    public let cpuPercent: Double

    private struct Tick: Decodable { let t_ms, footprint_mib, cpu_s: Double }

    /// `jsonl` is the watch's output file, whose last line may be cut. Nil with fewer than two ticks in the window.
    public init?(jsonl: String, from: Double, to: Double) {
        let ticks = jsonl.split(separator: "\n").compactMap { try? JSONDecoder().decode(Tick.self, from: Data($0.utf8)) }.filter { $0.t_ms <= to }
        let window = ticks.filter { $0.t_ms >= from }
        guard let first = window.first, let last = window.last, last.t_ms > first.t_ms else { return nil }
        footprintMiB = last.footprint_mib
        peakMiB = ticks.map(\.footprint_mib).max() ?? last.footprint_mib
        cpuPercent = (last.cpu_s - first.cpu_s) / ((last.t_ms - first.t_ms) / 1000) * 100
    }
}

/// The stalls StallWindow logged: `stall n=3 mct_ms=812.250`.
public func stallTimes(log: String) -> [Double] {
    log.split(separator: "\n").compactMap { line in
        line.firstMatch(of: /^stall n=\d+ mct_ms=([\d.]+)/).flatMap { Double($0.1) }
    }
}

/// PROTOCOL.md section 3: an instrument counts the stalls within 10 %.
public func withinTenPercent(counted: Int, forced: Int) -> Bool {
    forced > 0 && abs(Double(counted - forced)) <= 0.1 * Double(forced)
}
