#if TEST_TOOLS
    // Adapted from OpenBoard, mac/Sources/OpenBoard/Testing/SnapshotRunner.swift (MIT, Copyright (c) 2026 igorsyrbu and
    // OpenBoard contributors; the licence is in arms/swift/NOTICE).
    import AppKit
    import LabKit

    /// With `APP_SNAPSHOT=<dir>`, photographs every screen in light and dark as `<screen>-<mode>.png`, then quits.
    enum SnapshotRunner {
        static func runIfRequested(model: AppModel) async {
            guard let folder = ProcessInfo.processInfo.environment["APP_SNAPSHOT"] else { return }
            let output = URL(fileURLWithPath: folder, isDirectory: true)
            // A run that stalls (a main thread that never returns too) must still end.
            let watchdog = DispatchWorkItem { @Sendable in
                FileHandle.standardError.write(Data("SNAPSHOT not done after 300 s\n".utf8))
                exit(1)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 300, execute: watchdog)
            NSApp.activate()
            try? await Task.sleep(for: .milliseconds(800))
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else {
                fail("no window")
            }
            let chosen = model.theme.scheme
            do {
                try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
                for screen in LabScreen.allCases {
                    for scheme in [ThemeSettings.Scheme.light, .dark] {
                        model.theme.scheme = scheme
                        model.screen = screen
                        try await Task.sleep(for: .milliseconds(800))
                        try capture(window).write(
                            to: output.appending(path: "\(screen.rawValue)-\(scheme.rawValue).png"))
                    }
                }
            } catch {
                fail(String(describing: error))
            }
            watchdog.cancel()
            model.theme.scheme = chosen
            // A stress run asked for beside it follows in the same process.
            if StressRunner.requestedRounds == nil || model.failure != nil {
                exit(model.failure == nil ? 0 : 1)
            }
        }

        /// The window as AppKit draws it into a bitmap. Liquid Glass does not show in such an image.
        private static func capture(_ window: NSWindow) throws -> Data {
            guard let view = window.contentView?.superview ?? window.contentView,
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { fail("no bitmap") }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("no PNG") }
            return png
        }

        private static func fail(_ why: String) -> Never {
            FileHandle.standardError.write(Data("SNAPSHOT \(why)\n".utf8))
            exit(1)
        }
    }
#endif
