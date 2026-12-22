#if TEST_TOOLS
    // Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/SnapshotRunner.swift (MIT, Copyright (c) 2026 igorsyrbu and
    // OpenBoard contributors; the licence is in arms/swift/NOTICE).
    import LabKit
    import UIKit

    /// With `APP_SNAPSHOT=<dir>` (a host path: the simulator writes there), photographs every screen in light and dark as
    /// `<screen>-<mode>.png`, then quits.
    enum SnapshotRunner {
        static func runIfRequested(model: PhoneModel) async {
            guard let folder = ProcessInfo.processInfo.environment["APP_SNAPSHOT"] else { return }
            let output = URL(fileURLWithPath: folder, isDirectory: true)
            try? await Task.sleep(for: .milliseconds(1500))
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) else { fail("no window") }
            do {
                try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
                for screen in LabScreen.allCases {
                    for (mode, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
                        window.overrideUserInterfaceStyle = style
                        model.screen = screen
                        try await Task.sleep(for: .milliseconds(1200))
                        try capture(window).write(to: output.appending(path: "\(screen.rawValue)-\(mode).png"))
                    }
                }
            } catch {
                fail(String(describing: error))
            }
            // A stress run asked for beside it follows in the same process.
            if StressRunner.requestedRounds == nil || model.failure != nil {
                exit(model.failure == nil ? 0 : 1)
            }
        }

        private static func capture(_ window: UIWindow) throws -> Data {
            UIGraphicsImageRenderer(bounds: window.bounds).pngData { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
        }

        private static func fail(_ why: String) -> Never {
            FileHandle.standardError.write(Data("SNAPSHOT \(why)\n".utf8))
            exit(1)
        }
    }
#endif
