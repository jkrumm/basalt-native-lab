import AppKit
import LabKit
import SwiftUI
import UserNotifications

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
    /// A test run hosted by the app leaves the system's notifications alone.
    private static let hostsTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    let model = AppModel(reminders: hostsTests ? nil : SystemReminderCenter())
    private var notifications: DueNotificationDelegate?

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !Self.hostsTests else { return }
        let delegate = DueNotificationDelegate { [model] in model.openDue() }
        notifications = delegate
        UNUserNotificationCenter.current().delegate = delegate
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if TEST_TOOLS
            TestTools.openWindowIfNone(model)
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
