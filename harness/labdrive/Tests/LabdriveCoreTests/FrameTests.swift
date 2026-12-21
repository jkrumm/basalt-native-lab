import Testing
@testable import LabdriveCore

private let refresh = 1000.0 / 120

/// `n` refreshes; `hash` gives each its picture.
private func ticks(_ n: Int, _ hash: (Int) -> UInt64?) -> [FrameTick] {
    (0..<n).map { FrameTick(timeMs: Double($0) * refresh, hash: hash($0)) }
}

@Suite struct FrameTests {
    @Test func aFluidScrollHasNoHitch() throws {
        let s = try #require(Frames.scroll(ticks(1200) { UInt64($0) }, from: 0, to: 1199 * refresh, refreshMs: refresh))
        #expect(s.hitches == 0 && s.hitchRatio == 0 && s.frames == 1200)
        #expect(s.intervals.allSatisfy { abs($0 - refresh) < 1e-6 })
    }

    @Test func everyFortyMsStallIsOneHitch() throws {
        // 60 frames, then 4 refreshes on the last picture: what the stall control forces
        let s = try #require(Frames.scroll(ticks(64 * 20) { i in UInt64(i / 64 * 60 + min(i % 64, 59)) }, from: 0, to: Double(64 * 20 - 5) * refresh, refreshMs: refresh))
        #expect(s.hitches == 19)
        #expect(withinTenPercent(counted: s.hitches, forced: 20))
        #expect(abs(s.hitchRatio - 19 * 4 * refresh / (Double(64 * 20 - 5) * refresh / 1000)) < 1e-6)
    }

    @Test func anIdenticalFrameAndAnIdleRefreshAreBothDropped() throws {
        let same = try #require(Frames.scroll(ticks(10) { [0, 1, 2, 2, 2, 5, 6, 7, 8, 9][$0] }, from: 0, to: 9 * refresh, refreshMs: refresh))
        let idle = try #require(Frames.scroll(ticks(10) { [0, 1, 2, nil, nil, 5, 6, 7, 8, 9][$0] }, from: 0, to: 9 * refresh, refreshMs: refresh))
        #expect(same == idle)
        #expect(same.hitches == 1 && same.frames == 8)
    }

    @Test func aScreenThatFreezesIsAHitchToTheEnd() throws {
        let s = try #require(Frames.scroll(ticks(240) { UInt64(min($0, 119)) }, from: 0, to: 239 * refresh, refreshMs: refresh))
        #expect(s.hitches == 1 && s.intervals.last! > 900)
    }

    @Test func nothingMoved() { #expect(Frames.scroll(ticks(100) { _ in 1 }, from: 0, to: 800, refreshMs: refresh) == nil) }

    @Test func theFirstChangeAfterThePost() {
        let t = ticks(20) { $0 < 5 ? 1 : $0 < 12 ? 2 : 3 }
        #expect(Frames.firstChange(t, after: 6 * refresh + 1) == 12 * refresh)   // against what was shown then, not at the start
        #expect(Frames.firstChange(t, after: 13 * refresh) == nil)
        #expect(Frames.firstChange(ticks(3) { _ in nil }, after: 0) == nil)
        #expect(Frames.firstRefresh(t, atOrAfter: 6 * refresh + 1) == 7 * refresh)
    }

    @Test func medians() { #expect(median([3, 1, 2]) == 2 && median([1, 2]) == 1.5 && median([]) == nil) }
}

@Suite struct LineTests {
    @Test func signpostOfLogStream() {
        let line = #"{"eventType":"signpostEvent","subsystem":"com.jkrumm.basaltlab","signpostName":"lab.ready","machTimestamp":15193574905985,"processID":94572}"#
        #expect(Signpost(line: line) == Signpost(name: "lab.ready", pid: 94572, ticks: 15_193_574_905_985))
        #expect(Signpost(line: "Filtering the log data using ...") == nil)
    }

    @Test func usageOfAWatch() throws {
        let lines = (0...10).map { #"{"t_ms":\#($0 * 1000).0,"footprint_mib":\#($0 == 2 ? 300 : 100 + $0).0,"cpu_s":\#(Double($0) * 0.05),"procs":1}"# }
        let u = try #require(Usage(jsonl: lines.joined(separator: "\n") + "\n{\"t_ms\":99", from: 4000, to: 10_000))
        #expect(u.footprintMiB == 110 && u.peakMiB == 300)
        #expect(abs(u.cpuPercent - 5) < 1e-9)
        #expect(Usage(jsonl: lines[0], from: 0, to: 1000) == nil)
    }

    @Test func stallsOfTheFixture() {
        #expect(stallTimes(log: "hello\nstall n=1 mct_ms=812.250\nstall n=2 mct_ms=1312.500\n") == [812.25, 1312.5])
        #expect(withinTenPercent(counted: 55, forced: 50) && !withinTenPercent(counted: 56, forced: 50) && !withinTenPercent(counted: 0, forced: 0))
    }
}
