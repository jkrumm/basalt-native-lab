import Foundation
import LabCore
import UserNotifications
import os

/// One pending local notification: 09:00 on the card's due day.
public struct DueReminder: Equatable, Sendable {
    public static let hour = 9
    /// iOS keeps no more pending notifications per app, so the earliest days get them.
    public static let limit = 64

    public let cardID: UInt32
    public let title: String
    public let day: String

    public var identifier: String { "lab.due.\(cardID)" }

    public var fireComponents: DateComponents? {
        var parts = DueDay.components(day)
        parts?.hour = Self.hour
        parts?.minute = 0
        return parts
    }

    /// The reminders that should be pending: one per card whose 09:00 is still ahead.
    public static func planned(
        for cards: [Card], now: Date = .now, calendar: Calendar = DueDay.calendar
    ) -> [DueReminder] {
        let reminders = cards.compactMap { card in
            card.due.map { DueReminder(cardID: card.id, title: card.title, day: $0) }
        }
        .filter { reminder in
            guard let parts = reminder.fireComponents, let fire = calendar.date(from: parts) else { return false }
            return fire > now
        }
        .sorted { ($0.day, $0.cardID) < ($1.day, $1.cardID) }
        return Array(reminders.prefix(limit))
    }
}

/// The system's side of the reminders; a test stands in for it.
public protocol ReminderCenter: Sendable {
    /// Asks the person, only if the system has not asked before.
    func askPermission() async
    /// Makes these the pending reminders.
    func replace(with reminders: [DueReminder]) async
    /// The count read back from the pending list.
    func pendingCount() async -> Int
}

/// Keeps the pending notifications in step with the board. Its work runs one piece after the other, so a sync never
/// overtakes an earlier one, and one behind a permission question waits for the answer.
@MainActor
public final class DueScheduler {
    private let center: any ReminderCenter
    private var last: Task<Void, Never>?
    private nonisolated static let log = Logger(subsystem: "com.jkrumm.basaltlab", category: "due")

    public init(center: any ReminderCenter) {
        self.center = center
    }

    public func askPermission() {
        enqueue { [center] in await center.askPermission() }
    }

    public func sync(_ cards: [Card]) {
        let reminders = DueReminder.planned(for: cards)
        enqueue { [center] in
            await center.replace(with: reminders)
            let count = await center.pendingCount()
            Self.log.notice("lab.due-pending \(count, privacy: .public)")
            FileHandle.standardOutput.write(Data("lab.due-pending \(count)\n".utf8))
        }
    }

    /// Waits until everything asked for so far is done.
    public func settle() async {
        await last?.value
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        last = Task { [last] in
            await last?.value
            await work()
        }
    }
}

public struct SystemReminderCenter: ReminderCenter {
    public init() {}

    public func askPermission() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            FileHandle.standardError.write(Data("lab: notification permission: \(error)\n".utf8))
        }
    }

    public func replace(with reminders: [DueReminder]) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for reminder in reminders {
            guard let parts = reminder.fireComponents else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Card due today"
            content.body = reminder.title
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: reminder.identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            do {
                try await center.add(request)
            } catch {
                // Refused or never asked: the dates and the screen work without notifications.
                FileHandle.standardError.write(Data("lab: notification \(reminder.identifier): \(error)\n".utf8))
                return
            }
        }
    }

    public func pendingCount() async -> Int {
        await UNUserNotificationCenter.current().pendingNotificationRequests().count
    }
}

/// A chosen notification opens "Due". Set before the app finishes launching, so a choice that starts the app counts.
public final class DueNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let open: @MainActor @Sendable () -> Void

    public init(open: @escaping @MainActor @Sendable () -> Void) {
        self.open = open
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let open = open
        Task { @MainActor in open() }
        completionHandler()
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
