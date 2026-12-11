//
//  NotificationScheduler.swift
//  dailyplanner
//

import Foundation
import UserNotifications

/// Schedules a local notification at a DayTask's start time. The request
/// identifier is the task's id, so scheduling again replaces the old request
/// and cancelling never needs any extra bookkeeping.
enum NotificationScheduler {
    /// Asks for permission the first time; afterwards just reports the current state.
    static func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        default:
            return false
        }
    }

    /// iOS keeps at most 64 pending local notifications and silently drops the
    /// rest, so stay a little under it to leave room for edits made in between.
    private static let maxPending = 60

    private static func startDate(of task: DayTaskModel, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: task.startHour, minute: task.startMinute, second: 0, of: task.date)
    }

    /// Replaces any pending notification for `task`; adds a new one only if it is
    /// enabled and its start time is still in the future.
    static func reschedule(for task: DayTaskModel, calendar: Calendar = .current) {
        cancel(for: task)
        guard task.notifyEnabled,
              let start = startDate(of: task, calendar: calendar),
              start > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = task.name
        // Uses the app's 12h/24h setting. A task can end at 24:00, hence the % 24.
        let theme = ThemeManager.shared
        let startText = theme.formattedTime(hour: task.startHour, minute: task.startMinute)
        let endText = theme.formattedTime(hour: task.endHour % 24, minute: task.endMinute)
        content.body = "\(startText) – \(endText)"
        content.sound = .default

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: task.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    /// Re-books the soonest upcoming notifications (up to `maxPending`) and drops
    /// the rest. Run when the app becomes active: slots freed by notifications
    /// that already fired get refilled with the ones that did not fit earlier,
    /// and any notification left in an outdated format is rewritten.
    static func reconcile(_ tasks: [DayTaskModel], calendar: Calendar = .current) {
        let upcoming = tasks
            .compactMap { task -> (task: DayTaskModel, start: Date)? in
                guard task.notifyEnabled,
                      let start = startDate(of: task, calendar: calendar),
                      start > .now else { return nil }
                return (task, start)
            }
            .sorted { $0.start < $1.start }

        for (index, entry) in upcoming.enumerated() {
            if index < maxPending {
                reschedule(for: entry.task, calendar: calendar)
            } else {
                cancel(for: entry.task)
            }
        }
    }

    static func cancel(for task: DayTaskModel) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [task.id.uuidString])
    }
}

/// Without this, iOS silently drops notifications while the app is in the foreground.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
