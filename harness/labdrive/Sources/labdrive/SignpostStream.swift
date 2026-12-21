import Darwin
import Foundation
import LabdriveCore

/// The port's signposts, live from `log stream`. Each carries its own mach_continuous_time, so the stream's delay costs
/// waiting, not accuracy.
final class SignpostStream {
    private let process = Process()
    private let condition = NSCondition()
    private var seen: [Signpost] = []
    private var listening = false

    init() throws {
        // `log` block-buffers into a pipe; into a terminal it prints line by line.
        var primary: Int32 = 0, secondary: Int32 = 0
        guard openpty(&primary, &secondary, nil, nil, nil) == 0 else { throw LabError.failed("no pseudo terminal for log stream") }
        let reader = FileHandle(fileDescriptor: primary, closeOnDealloc: true)
        let writer = FileHandle(fileDescriptor: secondary, closeOnDealloc: true)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = ["stream", "--style", "ndjson", "--predicate", "subsystem == \"\(Signpost.subsystem)\" AND type == signpostEvent"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = writer
        process.standardError = writer
        try process.run()
        try? writer.close()
        Thread.detachNewThread { [weak self] in
            var rest = Data()
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { return }
                rest.append(chunk)
                while let newline = rest.firstIndex(of: 0x0A) {
                    let line = String(decoding: rest[rest.startIndex..<newline], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    rest = Data(rest[rest.index(after: newline)...])
                    self?.take(line)
                }
            }
        }
        condition.lock()
        defer { condition.unlock() }
        let deadline = Date().addingTimeInterval(20)
        while !listening { guard condition.wait(until: deadline) else { process.terminate(); throw LabError.failed("log stream did not start") } }
    }

    private func take(_ line: String) {
        condition.lock()
        defer { condition.unlock() }
        if line.hasPrefix("Filtering") { listening = true }
        if let post = Signpost(line: line) { seen.append(post) }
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

    func stop() {
        process.terminate()
        process.waitUntilExit()
    }
}
