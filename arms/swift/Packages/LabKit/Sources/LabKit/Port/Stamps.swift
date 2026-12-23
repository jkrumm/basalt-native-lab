#if os(iOS)
    import Darwin
    import Foundation

    /// The port's iPhone timestamps (docs/PROTOCOL.md section 4): `Documents/lab/results.jsonl`, one
    /// `{"signpost":<name>,"t":<ms of mach_continuous_time>}` line each, started over at every launch. The runner's ops
    /// are on the same clock, so `measure.sh` derives the KPIs from the two.
    public enum Stamps {
        public static let file = URL.documentsDirectory.appending(path: "lab/results.jsonl")

        /// Writes and reads stay in order on this queue, off the main thread.
        private static let queue = DispatchQueue(label: "com.jkrumm.basaltlab.stamps", qos: .utility)

        /// Starts the file over with the `exec` line: when the kernel created this process.
        public static func start(to url: URL = file) {
            let started = processStartMs()
            queue.async {
                do {
                    try FileManager.default.createDirectory(
                        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data().write(to: url)
                } catch {
                    report(error)
                }
                if let started { write("exec", started, to: url) }
            }
        }

        /// Appends a line stamped now; the write itself happens later.
        public static func append(_ signpost: String, to url: URL = file) {
            let now = nowMs()
            queue.async { write(signpost, now, to: url) }
        }

        /// Waits until every line asked for is on disk.
        public static func flush() {
            queue.sync {}
        }

        static func nowMs() -> Double {
            var timebase = mach_timebase_info_data_t()
            mach_timebase_info(&timebase)
            return Double(mach_continuous_time()) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000
        }

        /// The kernel's process start time (wall clock) moved onto the continuous clock; nil when it does not answer.
        static func processStartMs() -> Double? {
            var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            var wall = timeval()
            guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, gettimeofday(&wall, nil) == 0 else {
                return nil
            }
            let started = info.kp_proc.p_un.__p_starttime
            let age = Double(wall.tv_sec - started.tv_sec) * 1000 + Double(wall.tv_usec - started.tv_usec) / 1000
            return nowMs() - age
        }

        private static func write(_ signpost: String, _ t: Double, to url: URL) {
            do {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                let line = String(format: "{\"signpost\":\"%@\",\"t\":%.1f}\n", signpost, t)
                try handle.write(contentsOf: Data(line.utf8))
            } catch {
                report(error)
            }
        }

        private static func report(_ error: Error) {
            FileHandle.standardError.write(Data("lab: stamps: \(error)\n".utf8))
        }
    }
#endif
