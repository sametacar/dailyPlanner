//
//  WelcomeTaskSeeder.swift
//  dailyplanner
//
//  Created by vili on 23.11.2026.
//

import Foundation
import SwiftData

/// Puts a one-hour welcome task on a fresh install's timeline, so the first
/// launch doesn't open onto an empty day.
enum WelcomeTaskSeeder {
    static let duration = 60

    /// Inserts the welcome task at the next full hour (14:20 -> 15:00-16:00).
    /// If that hour is past midnight, or earlier than the timeline's first
    /// visible hour, it moves to the first visible hour instead.
    static func seed(now: Date = .now, firstHour: Int, modelContext: ModelContext, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        var date = today
        var startHour = calendar.component(.hour, from: now) + 1

        if startHour > 23 {
            date = calendar.date(byAdding: .day, value: 1, to: today) ?? today
            startHour = firstHour
        } else {
            startHour = max(startHour, firstHour)
        }

        let startMinutes = startHour * 60
        let endMinutes = min(startMinutes + duration, 24 * 60)

        let task = DayTaskModel(
            name: "welcome.task.name".localized,
            desc: "welcome.task.desc".localized,
            color: "#85B8FF",
            icon: "hand.wave.fill",
            date: date,
            startHour: startMinutes / 60,
            endHour: endMinutes / 60,
            startMinute: startMinutes % 60,
            endMinute: endMinutes % 60
        )
        modelContext.insert(task)
    }
}
