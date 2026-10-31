//
//  TimelineViewModel.swift
//  dailyplanner
//
//  Created by vili on 22.01.2026.
//

import SwiftUI

/// The days the timeline can show, as an offset from today.
enum PlanDay: Int, CaseIterable {
    case yesterday = -1
    case today = 0
    case tomorrow = 1

    /// Tint for the header date, so yesterday and tomorrow stand out from today.
    var dateColor: Color {
        switch self {
        case .yesterday:
            return .dpDayYesterday
        case .today:
            return .dpPrimaryText
        case .tomorrow:
            return .dpDayTomorrow
        }
    }

    var localizedName: String {
        switch self {
        case .yesterday:
            return "day.yesterday".localized
        case .today:
            return "day.today".localized
        case .tomorrow:
            return "day.tomorrow".localized
        }
    }
}

@Observable
class TimelineViewModel {
    /// The real current day; refreshed when the date rolls over.
    private(set) var today: Date = Date()

    /// Kept relative to today, so after midnight "today" moves to the new day.
    var selectedDay: PlanDay = .today

    /// The day the timeline shows and new tasks are saved to.
    var currentDate: Date {
        Calendar.current.date(byAdding: .day, value: selectedDay.rawValue, to: today) ?? today
    }

    var isViewingToday: Bool {
        selectedDay == .today
    }

    /// Yesterday can only be viewed, not edited.
    var isReadOnly: Bool {
        selectedDay == .yesterday
    }

    /// One slot per hour, from the first hour picked in Settings through 23:00
    /// (the last slot is 23:00-00:00). Recomputed when that setting changes.
    var timeSlots: [TimeSlot] {
        (ThemeManager.shared.timelineRange.firstHour...23).map { TimeSlot(hour: $0) }
    }

    /// Check if the day has changed and update today if needed
    /// Returns true if the date was updated
    @discardableResult
    func checkAndUpdateDate() -> Bool {
        let now = Date()
        let calendar = Calendar.current
        if !calendar.isDate(today, inSameDayAs: now) {
            today = now
            return true
        }
        return false
    }
}

struct TimeSlot: Identifiable {
    let hour: Int

    // Keyed by hour so slots keep their identity across recomputes.
    var id: Int { hour }
}
