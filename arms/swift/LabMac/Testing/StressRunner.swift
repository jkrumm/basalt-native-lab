#if TEST_TOOLS
    // Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/StressRunner.swift (MIT, Copyright (c) 2026 igorsyrbu and
    // OpenBoard contributors; the licence is in arms/swift/NOTICE).
    import AppKit
    import Darwin
    import LabKit

    /// With `APP_STRESS=<rounds>`, visits every screen that many times and logs the footprint after each round, so a leak
    /// shows as a number that keeps climbing. The screen rows add their own actions.
    enum StressRunner {
        /// `APP_STRESS` as a number of rounds; nil when unset or not a number, and then no stress run follows.
        static var requestedRounds: Int? { ProcessInfo.processInfo.environment["APP_STRESS"].flatMap(Int.init) }

        static func runIfRequested(model: AppModel) async {
            guard let rounds = requestedRounds else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            log("start \(footprint())")
            for round in 1...max(rounds, 1) {
                for screen in LabScreen.allCases {
                    model.screen = screen
                    try? await Task.sleep(for: .milliseconds(150))
                }
                log("round \(round) \(footprint())")
            }
            exit(model.failure == nil ? 0 : 1)
        }

        private static func log(_ line: String) {
            FileHandle.standardError.write(Data("STRESS \(line)\n".utf8))
        }

        private static func footprint() -> String {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            return status == KERN_SUCCESS ? "footprint \(info.phys_footprint >> 20) MB" : "footprint unknown"
        }
    }
#endif
