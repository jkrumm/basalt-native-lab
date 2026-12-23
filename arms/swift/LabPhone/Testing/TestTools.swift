// Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/TestTools.swift (MIT, Copyright (c) 2026 igorsyrbu and
// OpenBoard contributors; the licence is in arms/swift/NOTICE).
import SwiftUI

#if TEST_TOOLS
    enum TestTools {
        /// Ends a test run. `simctl launch` drops the exit code, so a lab that failed to open also says so on stderr, where
        /// swift-snap-phone reads it: the PNGs of its failure screen count like any others.
        static func finish(_ model: PhoneModel) -> Never {
            if let failure = model.failure {
                FileHandle.standardError.write(Data("TEST RUN failed: \(failure)\n".utf8))
                exit(1)
            }
            exit(0)
        }
    }
#endif

extension View {
    /// Starts the snapshot (`APP_SNAPSHOT`) or stress (`APP_STRESS`) runner when a test run asks; Debug builds only.
    func runsTestTools(_ model: PhoneModel) -> some View {
        #if TEST_TOOLS
            // In turn: both drive `model.screen`, and each ends the app when it is done.
            task {
                await SnapshotRunner.runIfRequested(model: model)
                await StressRunner.runIfRequested(model: model)
            }
        #else
            self
        #endif
    }
}
