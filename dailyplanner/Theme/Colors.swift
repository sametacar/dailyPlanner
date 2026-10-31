//
//  Colors.swift
//  dailyplanner
//
//  Created by vili on 22.01.2026.
//

import SwiftUI

extension Color {
    // MARK: - Background Colors
    static let dpAppBackground = Color("AppBackground")
    static let dpCardBackground = Color("CardBackground")
    static let dpTimelineBackground = Color("TimelineBackground")

    // MARK: - Text Colors
    static let dpPrimaryText = Color("PrimaryText")
    static let dpSecondaryText = Color("SecondaryText")
    static let dpAccentText = Color("AccentText")

    // MARK: - Day Colors
    // Soft red / light blue in dark mode, deeper tones in light mode so the
    // date stays readable on the white background.
    static let dpDayYesterday = Color("DayYesterday")
    static let dpDayTomorrow = Color("DayTomorrow")

    // MARK: - UI Element Colors
    static let dpSeparator = Color("SeparatorLine")
    static let dpTimelineLine = Color("TimelineLine")

    // MARK: - Task Colors
    static let dpTaskBlue = Color("TaskBlue")
    static let dpTaskGreen = Color("TaskGreen")
    static let dpTaskOrange = Color("TaskOrange")
    static let dpTaskPurple = Color("TaskPurple")
    static let dpTaskRed = Color("TaskRed")
}
