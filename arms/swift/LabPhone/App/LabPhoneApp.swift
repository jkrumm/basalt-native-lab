import LabKit
import SwiftUI
import UserNotifications

@main
struct LabPhoneApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            Shell(model: delegate.model)
                .runsTestTools(delegate.model)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// A test run hosted by the app leaves the system's notifications alone.
    private static let hostsTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    let model = PhoneModel(reminders: hostsTests ? nil : SystemReminderCenter())
    private var notifications: DueNotificationDelegate?

    func application(
        _ application: UIApplication,
        willFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        guard !Self.hostsTests else { return true }
        let delegate = DueNotificationDelegate { [model] in model.openDue() }
        notifications = delegate
        UNUserNotificationCenter.current().delegate = delegate
        return true
    }
}
