#if os(iOS)
    import Darwin
    import Foundation

    /// The port's iPhone memory (docs/PROTOCOL.md section 2): the process's own `phys_footprint`, one JSON line in
    /// `Documents/lab-footprint.jsonl` per `lab.ready`.
    public enum Footprint {
        public static let file = URL.documentsDirectory.appending(path: "lab-footprint.jsonl")

        /// `phys_footprint` of this process in MiB; nil when the kernel does not answer.
        public static func mib() -> Double? {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            return status == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : nil
        }

        /// Appends `{"t":<ms of mach_continuous_time>,"mib":<footprint>}`.
        public static func append(to url: URL = file) throws {
            guard let mib = mib() else { return }
            var timebase = mach_timebase_info_data_t()
            mach_timebase_info(&timebase)
            let ms = mach_continuous_time() * UInt64(timebase.numer) / UInt64(timebase.denom) / 1_000_000
            let line = Data(String(format: "{\"t\":%llu,\"mib\":%.1f}\n", ms, mib).utf8)
            if !FileManager.default.fileExists(atPath: url.path) {
                try line.write(to: url)
                return
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        }
    }
#endif
