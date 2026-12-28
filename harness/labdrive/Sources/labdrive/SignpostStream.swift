import Foundation
import LabdriveCore
import os
import SignpostTap

/// The signposts as the system delivers them, for the selftest alone: it needs an administrator, so a run reads the arm's
/// own `SignpostLog` instead, and the selftest compares the two.
final class SignpostStream {
    private let tap = SignpostTap()
    private let condition = NSCondition()
    private var seen: [Signpost] = []

    /// Proven now: a signpost of this process has to come back.
    static func open() throws -> SignpostStream {
        let stream = try SignpostStream()
        try stream.prove()
        return stream
    }

    private init() throws {
        do {
            try tap.start(withSubsystem: Signpost.subsystem) { [weak self] name, pid, ticks in self?.take(Signpost(name: name, pid: pid, ticks: ticks)) }
        } catch { throw LabError.notRun("signposts: \(error.localizedDescription)") }
    }

    private func prove() throws {
        let start = Clock.now(), log = OSLog(subsystem: Signpost.subsystem, category: "labdrive")
        for _ in 0..<20 {
            os_signpost(.event, log: log, name: "lab.probe")
            if wait("lab.probe", pid: getpid(), after: start, ms: 250) != nil { return }
        }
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

    /// The times of every `name` of `pid`, in the order delivered.
    func times(_ name: String, pid: pid_t) -> [Double] {
        condition.lock()
        defer { condition.unlock() }
        return seen.filter { $0.name == name && $0.pid == pid }.map { Clock.ms(ticks: $0.ticks) }
    }
}
