import Foundation
import LabdriveCore

/// The instrument against a window that says when it stalled (PROTOCOL.md section 3, positive controls).
enum Selftest {
    static let seconds = 30.0

    static func run(lane: Lane, root: URL?, sessionCheck: Bool) throws {
        try Desktop.preflight()
        if lane == .agent, sessionCheck {
            guard let root else { throw LabError.usage("selftest --lane agent runs the session check of a checkout: call it from one or pass --root") }
            guard try self.sessionCheck(root) == 0 else { throw LabError.notRun("session") }
        }

        guard let bin = Bundle.main.executableURL?.deletingLastPathComponent() else { throw LabError.usage("labdrive does not know its own path") }
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("labdrive-selftest-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        let posts = try SignpostStream.open(), display = DisplayStream()
        try display.start()
        defer { display.stop() }
        let file = SignpostLog(url: log.appendingPathExtension("signposts"))
        try file.reset()
        defer { try? FileManager.default.removeItem(at: file.url) }
        let environment = ["LAB_STALL": "1"].merging(file.environment) { $1 }
        let fixture = try ArmProcess(app: bin.appendingPathComponent("StallWindow"), arguments: [], environment: environment, log: log)
        defer { fixture.quit() }

        guard posts.wait("lab.ready", pid: fixture.pid, after: fixture.execMs, ms: 15_000) != nil else { throw LabError.failed("StallWindow gave no lab.ready") }
        Desktop.bringToFront(fixture.pid)
        Clock.sleep(ms: 2000)
        guard Desktop.isFront(fixture.pid), let window = Desktop.mainWindow(of: fixture.pid) else { throw LabError.failed("StallWindow is not frontmost") }
        display.watch(window.bounds)
        let start = Clock.now()
        Clock.sleep(ms: seconds * 1000)
        let end = Clock.now()
        Clock.sleep(ms: 200)
        guard Desktop.isFront(fixture.pid) else { throw LabError.failed("StallWindow lost the front to \(Desktop.frontName())") }

        let stalls = stallTimes(log: (try? String(contentsOf: log, encoding: .utf8)) ?? "").filter { (start...end).contains($0) }.count
        guard let stats = Frames.scroll(display.snapshot(), from: start, to: end, refreshMs: display.refreshMs) else { throw LabError.failed("the capture saw no motion") }
        let pass = withinTenPercent(counted: stats.hitches, forced: stalls)
        // The campaign's stall control counts signposts, so they have to arrive as the log says they were posted.
        let signposted = posts.count("lab.stall", pid: fixture.pid, from: start, to: end)
        // A run counts and times what the arm writes, so the file has to say what the stream says.
        let streamed = posts.times("lab.stall", pid: fixture.pid), written = try file.times("lab.stall")
        let apart = zip(streamed, written).map { abs($0 - $1) }.max() ?? .infinity
        say("selftest: file=\(written.count) stream=\(streamed.count) largest_difference=\(String(format: "%.3f", apart))ms")
        let doubled = stats.intervals.filter { $0 > 1.5 * display.refreshMs && $0 <= ScrollStats.hitchMs }.count
        say("selftest: hitches=\(stats.hitches) stalls=\(stalls) signposts=\(signposted) frames=\(stats.frames) doubled=\(doubled) hitch_ratio=\(String(format: "%.1f", stats.hitchRatio))ms/s \(pass ? "within" : "NOT within") 10 %")
        if streamed.count != written.count || apart > 0.5 { throw LabError.failed("the signpost file does not match the stream") }
        if !pass { throw LabError.failed("the hitch count is not within 10 % of the stalls") }
        if !withinTenPercent(counted: signposted, forced: stalls) { throw LabError.failed("the lab.stall signposts are not within 10 % of the logged stalls") }
    }

    /// scripts/session-check.sh: the five checks and thresholds of docs/spikes/session.md. Its lines go through as they are.
    static func sessionCheck(_ root: URL) throws -> Int32 {
        let p = Process()
        p.executableURL = root.appendingPathComponent("scripts/session-check.sh")
        p.currentDirectoryURL = root
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
