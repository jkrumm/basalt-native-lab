import Foundation
import LabdriveCore
import os
import SignpostTap

/// The port's signposts as they are posted. Each carries its own mach_continuous_time, so the delivery costs waiting, not
/// accuracy. Starting it proves it: a signpost of this process has to come back, else no arm is started.
final class SignpostStream {
    private let tap = SignpostTap()
    private let condition = NSCondition()
    private var seen: [Signpost] = []

    init() throws {
        do {
            try tap.start(withSubsystem: Signpost.subsystem) { [weak self] name, pid, ticks in self?.take(Signpost(name: name, pid: pid, ticks: ticks)) }
        } catch { throw LabError.notRun("signposts: \(error.localizedDescription)") }
        let start = Clock.now(), log = OSLog(subsystem: Signpost.subsystem, category: "labdrive")
        for _ in 0..<20 {
            os_signpost(.event, log: log, name: "lab.probe")
            if wait("lab.probe", pid: getpid(), after: start, ms: 250) != nil { return }
        }
        tap.stop()
        throw LabError.notRun("signposts: none of labdrive's own arrives")
    }

    private func take(_ post: Signpost) {
        condition.lock()
        defer { condition.unlock() }
        seen.append(post)
        condition.broadcast()
    }

    /// The time of the first `name` of `pid` at or after `after`, or nil after waiting `ms`.
    func wait(_ name: String, pid: pid_t, after: Double, ms: Double) -> Double? {
        let deadline = Date().addingTimeInterval(ms / 1000)
        condition.lock()
        defer { condition.unlock() }
        while true {
            if let hit = seen.first(where: { $0.name == name && $0.pid == pid && Clock.ms(ticks: $0.ticks) >= after }) { return Clock.ms(ticks: hit.ticks) }
            guard condition.wait(until: deadline) else { return nil }
        }
    }

    /// How many `name` of `pid` carry a time between `from` and `to`.
    func count(_ name: String, pid: pid_t, from: Double, to: Double) -> Int {
        condition.lock()
        defer { condition.unlock() }
        return seen.filter { $0.name == name && $0.pid == pid && (from...to).contains(Clock.ms(ticks: $0.ticks)) }.count
    }

    /// What the stream delivered so far, for the message of a wait that ran out.
    func report(pid: pid_t) -> String {
        condition.lock()
        defer { condition.unlock() }
        let names = seen.filter { $0.pid == pid }.map(\.name)
        let ended = tap.invalidation < 0 ? "" : ", the stream ended (reason \(tap.invalidation))"
        return "signposts of the arm: \(names.isEmpty ? "none" : names.joined(separator: " ")), of all processes: \(seen.count)\(ended)"
    }

    func stop() { tap.stop() }
}
