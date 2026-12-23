// Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/TestTools.swift (MIT, Copyright (c) 2026 igorsyrbu and
// OpenBoard contributors; the licence is in arms/swift/NOTICE).
import SwiftUI

#if TEST_TOOLS
    enum TestTools {
        /// Set by the first window that starts the runners: a second one must not drive the same model.
        static var started = false

        static var isTestRun: Bool {
            ProcessInfo.processInfo.environment["APP_SNAPSHOT"] != nil || StressRunner.requestedRounds != nil
        }

        /// Ends a test run. `open` drops the exit code, so a lab that failed to open also says so on stderr, where
        /// swift-snap reads it: the PNGs of its failure screen count like any others.
        static func finish(_ model: AppModel) -> Never {
            if let failure = model.failure {
                FileHandle.standardError.write(Data("TEST RUN failed: \(failure)\n".utf8))
                exit(1)
            }
            exit(0)
        }

        /// A run that stalls (a main thread that never returns too) must still end. Both runners exit the app, so nothing
        /// disarms this; a stress round gets a second on top.
        static func boundRun() {
            guard isTestRun else { return }
            let seconds = 300 + (StressRunner.requestedRounds ?? 0)
            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(seconds)) { @Sendable in
                FileHandle.standardError.write(Data("TEST RUN not done after \(seconds) s\n".utf8))
                exit(1)
            }
        }

        /// SwiftUI opens no window while the console is locked, so a test run would wait for ever. Such a run opens its
        /// own window on the same shell; a locked screen does not matter to a bitmap AppKit draws itself.
        static func openWindowIfNone(_ model: AppModel) {
            guard isTestRun else { return }
            Task {
                try? await Task.sleep(for: .seconds(3))
                guard !started else { return }
                FileHandle.standardError.write(Data("SNAPSHOT SwiftUI opened no window, opening one\n".utf8))
                let controller = NSHostingController(rootView: Shell(model: model).runsTestTools(model))
                controller.sceneBridgingOptions = [.toolbars, .title]
                let window = NSWindow(contentViewController: controller)
                window.styleMask.insert(.fullSizeContentView)
                // The bridged title shows only from the first screen change on.
                window.title = model.screen.title
                window.orderFrontRegardless()
                // The run must end even when this window never appears either.
                try? await Task.sleep(for: .seconds(10))
                guard !started else { return }
                FileHandle.standardError.write(Data("SNAPSHOT no window can be drawn\n".utf8))
                exit(1)
            }
        }
    }
#endif

extension View {
    /// Starts the snapshot (`APP_SNAPSHOT`) or stress (`APP_STRESS`) runner when a test run asks; Debug builds only.
    func runsTestTools(_ model: AppModel) -> some View {
        #if TEST_TOOLS
            // In turn: both drive `model.screen`, and each ends the app when it is done.
            task {
                guard !TestTools.started else { return }
                TestTools.started = true
                TestTools.boundRun()
                await SnapshotRunner.runIfRequested(model: model)
                await StressRunner.runIfRequested(model: model)
            }
        #else
            self
        #endif
    }
}
