import AppKit
import LabKit
import SwiftUI

@main
struct LabMacApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private var model: AppModel { delegate.model }

    var body: some Scene {
        Window("Basalt Lab", id: "main") {
            Shell(model: model)
                .runsTestTools(model)
        }
        .defaultSize(width: 1280, height: 800)
        .restorationBehavior(.disabled)
        .commands { LabCommands(model: model) }

        MenuBarExtra("Basalt Lab", systemImage: "square.stack.3d.up") {
            MenuExtra(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if TEST_TOOLS
            TestTools.openWindowIfNone(model)
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
