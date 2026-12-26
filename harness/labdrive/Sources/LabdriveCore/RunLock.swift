import Foundation

/// One run drives this machine at a time: a second one takes the front, and both read wrong. The kernel drops the lock
/// with its process, so no run leaves a stale one.
public final class RunLock {
    private let descriptor: Int32

    public init(file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Close-on-exec: an arm or a tool that outlives the run must not keep the machine.
        descriptor = open(file.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw LabError.notRun("cannot open \(file.path): \(String(cString: strerror(errno)))") }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let why = errno
            var text = [UInt8](repeating: 0, count: 16)
            let n = read(descriptor, &text, text.count)
            close(descriptor)
            guard why == EWOULDBLOCK else { throw LabError.notRun("cannot lock \(file.path): \(String(cString: strerror(why)))") }
            let holder = String(decoding: text.prefix(max(0, n)), as: UTF8.self)
            throw LabError.notRun("another labdrive run holds this machine (pid \(holder.isEmpty ? "unknown" : holder))")
        }
        ftruncate(descriptor, 0)
        _ = "\(getpid())".withCString { write(descriptor, $0, strlen($0)) }
    }

    deinit { close(descriptor) }
}
