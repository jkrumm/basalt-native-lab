// Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/TestTools.swift (MIT, Copyright (c) 2026 igorsyrbu and
// OpenBoard contributors; the licence is in arms/swift/NOTICE).
import SwiftUI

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
