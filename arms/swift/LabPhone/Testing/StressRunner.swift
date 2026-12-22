#if TEST_TOOLS
    // Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/StressRunner.swift (MIT, Copyright (c) 2026 igorsyrbu and
    // OpenBoard contributors; the licence is in arms/swift/NOTICE).
    import Foundation
    import LabKit

    /// With `APP_STRESS=<rounds>`, visits every screen that many times and logs the footprint after each round, so a leak
    /// shows as a number that keeps climbing. The screen rows add their own actions.
    enum StressRunner {
        /// `APP_STRESS` as a number of rounds; nil when unset or not a number, and then no stress run follows.
        static var requestedRounds: Int? { ProcessInfo.processInfo.environment["APP_STRESS"].flatMap(Int.init) }

        static func runIfRequested(model: PhoneModel) async {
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
            Footprint.mib().map { "footprint \(Int($0)) MB" } ?? "footprint unknown"
        }
    }
#endif
