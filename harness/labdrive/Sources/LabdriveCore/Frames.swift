/// One refresh of the display as the capture stream reported it, on mach_continuous_time.
public struct FrameTick: Equatable, Sendable {
    public let timeMs: Double
    /// Hash of the watched region; nil when the display had nothing new.
    public let hash: UInt64?

    public init(timeMs: Double, hash: UInt64?) {
        self.timeMs = timeMs
        self.hash = hash
    }
}

/// Frame pacing of one scripted motion.
public struct ScrollStats: Codable, Equatable, Sendable {
    /// ms between consecutive different frames.
    public let intervals: [Double]
    /// Different frames shown.
    public let frames: Int
    /// Intervals over `hitchMs`: what a 40 ms stall leaves.
    public let hitches: Int
    /// ms of hitch per second of motion: the time beyond one refresh of every interval over 1.5 refreshes.
    public let hitchRatio: Double

    /// Between 3 and 4 refreshes at 120 Hz, so capture jitter around a whole number of refreshes never decides a
    /// hitch. A 40 ms stall leaves at least 33 ms, and one dropped frame at 60 Hz (33 ms) counts.
    public static let hitchMs = 29.0
}

public enum Frames {
    /// Pacing between two times. An identical frame during the motion is a dropped frame, so only a changed one ends an
    /// interval; a screen that froze before the end is one last interval. Nil when nothing moved.
    public static func scroll(_ ticks: [FrameTick], from: Double, to: Double, refreshMs: Double) -> ScrollStats? {
        var last = ticks.last(where: { $0.timeMs < from && $0.hash != nil })?.hash
        var shown: [Double] = []
        for t in ticks where t.timeMs >= from && t.timeMs <= to {
            guard let hash = t.hash, hash != last else { continue }
            shown.append(t.timeMs)
            last = hash
        }
        guard shown.count > 1, let end = shown.last else { return nil }
        var intervals = zip(shown.dropFirst(), shown).map { $0 - $1 }
        if to - end > ScrollStats.hitchMs { intervals.append(to - end) }
        let late = intervals.filter { $0 > 1.5 * refreshMs }.reduce(0) { $0 + $1 - refreshMs }
        return ScrollStats(
            intervals: intervals, frames: shown.count, hitches: intervals.filter { $0 > ScrollStats.hitchMs }.count,
            hitchRatio: late / ((to - from) / 1000))
    }

    /// The first frame after `time` that differs from what was on screen at `time`. A display time can lie a few ms
    /// ahead of its delivery, so when no tick is that old, the first one (what the watch began with) is what was on screen.
    public static func firstChange(_ ticks: [FrameTick], after time: Double) -> Double? {
        let seen = ticks.last(where: { $0.timeMs <= time && $0.hash != nil }) ?? ticks.first(where: { $0.hash != nil })
        guard let before = seen?.hash else { return nil }
        return ticks.first(where: { $0.timeMs > time && $0.hash != nil && $0.hash != before })?.timeMs
    }

    /// How much of the watched pixels differs once a palette or sheet has left: it covers far more than this, and a
    /// caret or a highlight far less.
    public static let dismissShare = 0.02

    /// The share of pixels that differ; all of them when the two are not the same size.
    public static func changedShare(_ before: [UInt32], _ after: [UInt32]) -> Double {
        guard before.count == after.count, !before.isEmpty else { return 1 }
        return Double(zip(before, after).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }) / Double(before.count)
    }

    /// From this share of `photos.grid` on, the thumbnails are on screen: 20 of the 35 cells or more. Blank cells and
    /// placeholders read 0.06 at most, a full grid 0.6 or more (frames of the five Mac arms).
    public static let gridShown = 0.5

    /// The share of pixels (BGRA words) that are not the most common colour.
    public static func offColourShare(_ pixels: [UInt32]) -> Double {
        var counts: [UInt32: Int] = [:]
        for p in pixels { counts[p, default: 0] += 1 }
        guard let common = counts.max(by: { $0.value < $1.value })?.key else { return 0 }
        let far = counts.reduce(0) { sum, colour in
            let apart = [0, 8, 16].contains { abs(Int(colour.key >> $0 & 255) - Int(common >> $0 & 255)) > 6 }
            return apart ? sum + colour.value : sum
        }
        return Double(far) / Double(pixels.count)
    }

    /// The first refresh at or after `time`, changed or not.
    public static func firstRefresh(_ ticks: [FrameTick], atOrAfter time: Double) -> Double? {
        ticks.first(where: { $0.timeMs >= time })?.timeMs
    }
}

public func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let s = values.sorted()
    return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
}
