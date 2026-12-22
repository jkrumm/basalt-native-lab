import AppKit
import LabKit
import SwiftUI

@main
struct LabMacApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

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
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
