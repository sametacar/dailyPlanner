//
//  DailyTimelineView.swift
//  dailyplanner
//
//  Created by vili on 22.01.2026.
//

import SwiftUI
import SwiftData
import Combine

/// Symmetric gap kept between a task card and the hour lines above/below it,
/// so the card reads as centered/inset within its slot rather than touching
/// the grid lines. Shared between the Y-offset calculation and the card's
/// own height so both sides of the gap stay equal.
private let taskVerticalPadding: CGFloat = 0.5

struct DailyTimelineView: View {
    @State private var viewModel = TimelineViewModel()
    @State private var currentTime = Date()
    @State private var showEmptyYesterdayAlert = false
    @State private var showOverwriteConfirmAlert = false
    @State private var highlightedTaskId: UUID?
    @State private var highlightEpoch: Int = 0
    @State private var lastHighlightComputeTime: Date = .distantPast
    @State private var isBulkDeleting = false
    @State private var bulkDeleteEffect = DeleteEffectStyle.shatter
    @State private var hasScrolledToCurrentHour = false
    @State private var backgroundedAt: Date?
    /// The card that was just dropped onto the timeline, so only it plays the drop-in effect.
    @State private var justAddedTaskId: UUID?
    @State private var justAddedEffect = DropEffectStyle.pop
    /// The one card showing its resize handles / schedule button. Owned here
    /// so a tap on empty timeline space can deselect it.
    @State private var selectedTaskId: UUID?
    /// Side the next day slides in from: tomorrow comes from the right, yesterday from the left.
    @State private var dayTransitionEdge: Edge = .trailing
    @Binding var showTasks: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ThemeManager.self) private var themeManager
    @Query private var dayTasks: [DayTaskModel]

    let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            // Date Header with Tasks Toggle
            HStack {
                // Day switcher: tapping the date opens a menu with
                // yesterday (view only), today and tomorrow
                Menu {
                    Picker("", selection: daySelection) {
                        ForEach(PlanDay.allCases, id: \.self) { day in
                            Text(day.localizedName)
                                .tag(day)
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(viewModel.selectedDay.localizedName)
                            .contentTransition(.numericText())
                            .font(.caption)
                            .foregroundStyle(Color.dpSecondaryText)

                        HStack(spacing: 4) {
                            Text(viewModel.currentDate, format: .dateTime.day().month(.abbreviated))
                                .contentTransition(.numericText(value: Double(viewModel.selectedDay.rawValue)))
                                .environment(\.locale, themeManager.currentLocale)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .foregroundStyle(viewModel.selectedDay.dateColor)

                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.dpSecondaryText)
                        }
                    }
                    .animation(Self.daySwitchAnimation, value: viewModel.selectedDay)
                }

                // Copies the previous day's plan onto the shown day
                if !viewModel.isReadOnly {
                    Button(action: {
                        copyYesterdayTasks()
                    }) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.title3)
                            .foregroundStyle(Color.dpPrimaryText)
                    }
                    .padding(.leading, 8)
                }

                Spacer()
                if !showTasks {
                    NavigationLink {
                        SettingsView()
                            .environment(themeManager)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.title3)
                            .foregroundStyle(Color.dpPrimaryText)
                    }
                    .padding(.trailing, 8)

                    Spacer()
                        .frame(width: 16)

                    Button(action: {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            showTasks.toggle()
                        }
                    }) {
                        Image(systemName: "sidebar.right")
                            .font(.title3)
                            .foregroundStyle(Color.dpPrimaryText)
                    }
                }
            }
            .padding()
            .background(Color.dpAppBackground)
            .foregroundStyle(Color.dpPrimaryText)
            .alert("copyplan.empty.title".localized, isPresented: $showEmptyYesterdayAlert) {
                Button("copyplan.button.ok".localized, role: .cancel) {}
            } message: {
                Text(viewModel.isViewingToday ? "copyplan.empty.message".localized : "copyplan.tomorrow.empty.message".localized)
            }
            .alert(viewModel.isViewingToday ? "copyplan.overwrite.title".localized : "copyplan.tomorrow.overwrite.title".localized,
                   isPresented: $showOverwriteConfirmAlert) {
                Button("delete.button.cancel".localized, role: .cancel) {}
                Button("copyplan.button.overwrite".localized, role: .destructive) {
                    performCopyYesterdayTasks()
                }
            } message: {
                Text(viewModel.isViewingToday ? "copyplan.overwrite.message".localized : "copyplan.tomorrow.overwrite.message".localized)
            }

            Divider()
                .background(Color.dpSeparator)

            // Timeline
            ScrollViewReader { proxy in
                ScrollView {
                    // Wraps the per-day timeline so its slide in/out has a
                    // container to animate within (see .id/.transition below).
                    ZStack(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            // Background: Time slots. A plain VStack (at most 24 rows)
                            // so every row exists up front and the launch scroll can
                            // always reach the current hour, even far down the day.
                            VStack(spacing: 0) {
                                ForEach(viewModel.timeSlots) { slot in
                                    TimeSlotRow(
                                        timeSlot: slot,
                                        currentDate: viewModel.currentDate,
                                        acceptsDrops: !viewModel.isReadOnly
                                    ) { taskTransfer in
                                        createDayTask(from: taskTransfer, at: slot.hour)
                                    }
                                    .id(Self.scrollID(forHour: slot.hour))
                                }

                                ClosingTimeRow()
                            }
                            .background(Color.dpTimelineBackground)
                            .onTapGesture {
                                guard selectedTaskId != nil else { return }
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedTaskId = nil
                                }
                            }

                            // Foreground: Tasks overlay
                            ForEach(visibleTasks) { task in
                                DayTaskCard(task: task, allTasks: todayTasks, isHighlighted: task.id == highlightedTaskId, highlightEpoch: highlightEpoch, isBulkDeleting: isBulkDeleting, bulkDeleteEffect: bulkDeleteEffect, isReadOnly: viewModel.isReadOnly, dropEffect: task.id == justAddedTaskId ? justAddedEffect : nil, selectedTaskId: $selectedTaskId)
                                    .offset(y: calculateYOffset(for: task))
                            }

                            // Current time indicator
                            if let offset = calculateCurrentTimeOffset() {
                                CurrentTimeIndicator()
                                    .offset(y: offset)
                            }

                            // Short hour tick marks - an independent, always-static top
                            // layer, so they're never affected by per-row drag/hover state.
                            // The extra last tick marks the closing 00:00.
                            ForEach(0...viewModel.timeSlots.count, id: \.self) { index in
                                Rectangle()
                                    .fill(Color.dpTimelineLine.opacity(0.4))
                                    .frame(width: 8, height: 1.5)
                                    .padding(.leading, 68)
                                    .offset(y: CGFloat(index) * 60)
                                    .allowsHitTesting(false)
                            }

                            // Single continuous vertical divider spanning the entire
                            // page (including the top padding above the first hour), instead
                            // of relying on each row's own divider lining up seamlessly.
                            Rectangle()
                                .fill(Color.dpTimelineLine)
                                .frame(width: 1, height: CGFloat(viewModel.timeSlots.count) * 60 + 12)
                                .padding(.leading, 72)
                                .offset(y: -12)
                                .allowsHitTesting(false)
                        }
                        .padding(.top, 12)
                        // A new identity per day, so switching days slides the
                        // whole timeline in from the side instead of swapping it.
                        .id(viewModel.selectedDay)
                        .transition(.push(from: dayTransitionEdge))
                    }
                    // Driven by the value rather than withAnimation in the
                    // picker, since a menu selection can drop that animation.
                    .animation(Self.daySwitchAnimation, value: viewModel.selectedDay)
                }
                .onReceive(timer) { _ in
                    currentTime = Date()
                    // Check if day changed (e.g., past midnight)
                    viewModel.checkAndUpdateDate()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        // App came to foreground - check if day changed
                        viewModel.checkAndUpdateDate()
                        computeHighlightedTask()
                        // Coming back after a long break counts as opening the app,
                        // while a quick app switch keeps the user's day and scroll position.
                        if let backgroundedAt, Date().timeIntervalSince(backgroundedAt) > 30 * 60 {
                            viewModel.selectedDay = .today
                            scrollToCurrentHour(proxy)
                        }
                        backgroundedAt = nil
                    } else if newPhase == .background {
                        backgroundedAt = Date()
                    }
                }
                .onAppear {
                    // onAppear also fires when returning from Settings, so only
                    // the first one may move the timeline.
                    guard !hasScrolledToCurrentHour else { return }
                    hasScrolledToCurrentHour = true
                    scrollToCurrentHour(proxy)
                }
                .onChange(of: viewModel.selectedDay) { _, _ in
                    // Spotlight the current task again when coming back to today
                    lastHighlightComputeTime = .distantPast
                    computeHighlightedTask()
                }
            }
        }
        .background(Color.dpTimelineBackground)
        .onAppear {
            computeHighlightedTask()
        }
        .task {
            await cleanupOldTasks()
        }
    }

    /// Brings the current hour into view, keeping the previous hour visible above it.
    /// Before the timeline's first hour it stays where it is.
    private func scrollToCurrentHour(_ proxy: ScrollViewProxy) {
        let hour = Calendar.current.component(.hour, from: Date())
        guard hour >= firstHour else { return }
        let targetID = Self.scrollID(forHour: max(hour - 1, firstHour))

        // Deferred so the first layout pass has finished on launch.
        DispatchQueue.main.async {
            proxy.scrollTo(targetID, anchor: .top)
        }
    }

    /// Timing of the day switch slide (and the header date roll that goes with it).
    private static let daySwitchAnimation: Animation = .easeInOut(duration: 0.5)

    /// Day picker binding that also picks the slide direction for the switch
    /// (timeline push + date text roll, animated via .animation(value:)).
    private var daySelection: Binding<PlanDay> {
        Binding(
            get: { viewModel.selectedDay },
            set: { newDay in
                guard newDay != viewModel.selectedDay else { return }
                dayTransitionEdge = newDay.rawValue > viewModel.selectedDay.rawValue ? .trailing : .leading
                viewModel.selectedDay = newDay
            }
        )
    }

    /// Scroll target for an hour row. A string, so it can't collide with the
    /// plain Int ids of other ForEach content (e.g. the hour tick marks).
    private static func scrollID(forHour hour: Int) -> String {
        "hour-\(hour)"
    }

    /// Picks the task that's happening right now, or the nearest upcoming one today,
    /// so the launch animation can spotlight it instead of animating every icon.
    ///
    /// Debounced: cold launch fires both .onAppear and the scenePhase -> .active
    /// transition within milliseconds of each other, and their exact ordering isn't
    /// guaranteed. Skipping calls that land within 1s of the previous one collapses
    /// that double-fire into one, while a genuine return from the background (seconds
    /// or minutes later) always passes through.
    private func computeHighlightedTask() {
        let now = Date()
        guard now.timeIntervalSince(lastHighlightComputeTime) > 1.0 else { return }
        lastHighlightComputeTime = now

        // Only today has a "current" task
        guard viewModel.isViewingToday else {
            highlightedTaskId = nil
            return
        }

        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: now)
        let nowTotalMinutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)

        if let current = visibleTasks.first(where: { $0.startTotalMinutes <= nowTotalMinutes && nowTotalMinutes < $0.endTotalMinutes }) {
            highlightedTaskId = current.id
        } else if let next = visibleTasks.filter({ $0.startTotalMinutes > nowTotalMinutes }).sorted(by: { $0.startTotalMinutes < $1.startTotalMinutes }).first {
            highlightedTaskId = next.id
        } else {
            highlightedTaskId = nil
        }
        highlightEpoch += 1
    }

    /// Clean up DayTasks older than 90 days (runs async in background, once per day)
    private func cleanupOldTasks() async {
        let calendar = Calendar.current
        let today = Date()

        // Check if cleanup already ran today
        let lastCleanupKey = "lastTaskCleanupDate"
        if let lastCleanup = UserDefaults.standard.object(forKey: lastCleanupKey) as? Date,
           calendar.isDate(lastCleanup, inSameDayAs: today) {
            return
        }

        guard let cutoffDate = calendar.date(byAdding: .day, value: -90, to: today) else {
            return
        }

        let oldTasks = dayTasks.filter { $0.date < cutoffDate }

        // Mark cleanup as done for today (even if no tasks to delete)
        UserDefaults.standard.set(today, forKey: lastCleanupKey)

        if oldTasks.isEmpty {
            return
        }

        // Delete on main actor since modelContext is main-thread bound
        await MainActor.run {
            for task in oldTasks {
                modelContext.delete(task)
            }
            print("🧹 Cleaned up \(oldTasks.count) tasks older than 90 days")
        }
    }

    /// Get tasks for the shown day
    private var todayTasks: [DayTaskModel] {
        let calendar = Calendar.current
        return dayTasks.filter { task in
            calendar.isDate(task.date, inSameDayAs: viewModel.currentDate)
        }
    }

    /// First hour shown on the timeline, as picked in Settings.
    private var firstHour: Int {
        themeManager.timelineRange.firstHour
    }

    /// Today's tasks that fall within the timeline's hours. Tasks starting
    /// before the first hour (e.g. 03:00 after switching back to 06:00) are
    /// kept, just not shown; conflict checks still use all of todayTasks.
    private var visibleTasks: [DayTaskModel] {
        todayTasks.filter { $0.startTotalMinutes >= firstHour * 60 }
    }

    /// Calculate Y offset for task based on start hour
    private func calculateYOffset(for task: DayTaskModel) -> CGFloat {
        let slotHeight: CGFloat = 60

        // Minutes from the timeline start (0 for the first hour, 60 for the next, etc.)
        let minutesFromStart = task.startTotalMinutes - firstHour * 60

        // Small symmetric gap from the hour line, matching the equal gap
        // subtracted from the card's height so it sits centered/inset within
        // its slot instead of touching the hour lines above and below.
        return CGFloat(minutesFromStart) / 60.0 * slotHeight + taskVerticalPadding
    }

    /// Calculate Y offset for current time indicator
    private func calculateCurrentTimeOffset() -> CGFloat? {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: currentTime)
        guard let hour = components.hour, let minute = components.minute else { return nil }

        let slotHeight: CGFloat = 60

        // The current time only exists on today's timeline
        guard viewModel.isViewingToday else { return nil }

        // Only show indicator during timeline hours
        guard hour >= firstHour else { return nil }

        // Calculate slot index (0 for the first hour, 1 for the next, etc.)
        let slotIndex = hour - firstHour

        // Calculate offset within the hour based on minutes
        let minuteOffset = (CGFloat(minute) / 60.0) * slotHeight

        return CGFloat(slotIndex) * slotHeight + minuteOffset
    }

    /// Create and save a new DayTaskModel from dropped task, fitted into
    /// whatever free time actually remains in the dropped hour.
    private func createDayTask(from transfer: TaskTransfer, at hour: Int) {
        guard let range = fittedDropRange(forHour: hour) else {
            print("Cannot place task at \(hour):00 - no free gap in that hour")
            return
        }

        let dayTask = DayTaskModel(
            from: transfer,
            date: viewModel.currentDate,
            startHour: range.startMinutes / 60,
            endHour: range.endMinutes / 60,
            startMinute: range.startMinutes % 60,
            endMinute: range.endMinutes % 60
        )
        justAddedEffect = themeManager.animationsEnabled ? DropEffectStyle.next() : .pop
        justAddedTaskId = dayTask.id
        modelContext.insert(dayTask)
        NotificationScheduler.reschedule(for: dayTask)
        // Cleared once the effect has played, so the card doesn't pop in
        // again when it reappears later (e.g. after switching days).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if justAddedTaskId == dayTask.id {
                justAddedTaskId = nil
            }
        }
        print("DayTaskModel created: \(dayTask.name) at \(range.startMinutes / 60):\(range.startMinutes % 60)")
    }

    /// Finds a conflict-free time range to place a newly dropped task in.
    /// Returns the full hour when it's entirely empty; otherwise the
    /// largest free gap inside that hour, so e.g. dropping onto an hour
    /// that already has a 9:00-9:30 task fits the new task into the
    /// remaining 9:30-10:00 instead of overlapping it. Returns nil if no
    /// gap in that hour is big enough to be worth placing a task in.
    private func fittedDropRange(forHour hour: Int) -> (startMinutes: Int, endMinutes: Int)? {
        let hourStart = hour * 60
        let hourEnd = hourStart + 60
        let minGapMinutes = 15

        let busyIntervals = todayTasks
            .map { (max($0.startTotalMinutes, hourStart), min($0.endTotalMinutes, hourEnd)) }
            .filter { $0.0 < $0.1 }
            .sorted { $0.0 < $1.0 }

        var gaps: [(Int, Int)] = []
        var cursor = hourStart
        for (busyStart, busyEnd) in busyIntervals {
            if busyStart > cursor {
                gaps.append((cursor, busyStart))
            }
            cursor = max(cursor, busyEnd)
        }
        if cursor < hourEnd {
            gaps.append((cursor, hourEnd))
        }

        guard let largestGap = gaps
            .filter({ $0.1 - $0.0 >= minGapMinutes })
            .max(by: { ($0.1 - $0.0) < ($1.1 - $1.0) })
        else { return nil }

        return (largestGap.0, largestGap.1)
    }

    /// Entry point for the "copy yesterday" button, which copies the day before the
    /// shown one (yesterday onto today, today onto tomorrow). Decides whether to copy
    /// directly, warn that there's nothing to copy, or ask before overwriting the plan.
    private func copyYesterdayTasks() {
        let calendar = Calendar.current
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: viewModel.currentDate) else { return }

        let yesterdayTasks = DayPlanCopier.tasks(in: dayTasks, on: yesterday, calendar: calendar)
        guard !yesterdayTasks.isEmpty else {
            showEmptyYesterdayAlert = true
            return
        }

        if todayTasks.isEmpty {
            performCopyYesterdayTasks()
        } else {
            showOverwriteConfirmAlert = true
        }
    }

    /// Actually performs the copy: deletes today's tasks (if any) and copies yesterday's plan.
    private func performCopyYesterdayTasks() {
        let calendar = Calendar.current
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: viewModel.currentDate) else { return }

        let yesterdayTasks = DayPlanCopier.tasks(in: dayTasks, on: yesterday, calendar: calendar)
        let tasksToReplace = todayTasks

        guard !tasksToReplace.isEmpty else {
            DayPlanCopier.copy(yesterdayTasks, to: viewModel.currentDate, replacing: tasksToReplace, modelContext: modelContext)
            print("Copied \(yesterdayTasks.count) task(s) from yesterday to today")
            return
        }

        // Play a delete effect on today's existing cards before replacing them
        let effect = themeManager.animationsEnabled
            ? DeleteEffectStyle.next(shortestCardMinutes: tasksToReplace.map(\.durationMinutes).min() ?? 60)
            : .shatter
        bulkDeleteEffect = effect
        isBulkDeleting = true
        DispatchQueue.main.asyncAfter(deadline: .now() + effect.duration) {
            DayPlanCopier.copy(yesterdayTasks, to: viewModel.currentDate, replacing: tasksToReplace, modelContext: modelContext)
            isBulkDeleting = false
            print("Copied \(yesterdayTasks.count) task(s) from yesterday to today")
        }
    }
}

/// Card view for displaying a DayTaskModel in the timeline
struct DayTaskCard: View {
    let task: DayTaskModel
    let allTasks: [DayTaskModel]
    let isHighlighted: Bool
    let highlightEpoch: Int
    let isBulkDeleting: Bool
    /// The delete effect every card plays when the whole day is replaced.
    let bulkDeleteEffect: DeleteEffectStyle
    /// Yesterday's cards can't be selected, resized, rescheduled or deleted.
    let isReadOnly: Bool
    /// Set while the card is just dropped onto the timeline: plays that entrance effect once.
    let dropEffect: DropEffectStyle?
    /// Shared with the timeline so only one card is selected at a time and
    /// tapping empty space clears it.
    @Binding var selectedTaskId: UUID?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager
    private var isSelected: Bool {
        get { selectedTaskId == task.id }
        nonmutating set {
            if newValue {
                selectedTaskId = task.id
            } else if selectedTaskId == task.id {
                selectedTaskId = nil
            }
        }
    }
    @State private var showDeleteAlert = false
    @State private var isDeleting = false
    @State private var deleteEffect = DeleteEffectStyle.shatter
    @State private var pulsedEpoch: Int = -1
    @State private var iconPulseScale: CGFloat = 1.0
    @State private var activeResizeMode: ResizeMode?
    @State private var liveResizeOffset: CGFloat = 0
    @State private var showScheduleSheet = false

    private let slotHeight: CGFloat = 60
    private let minuteStep = 15
    private let minDurationMinutes = 15

    // The inline schedule button wants ~56pt of vertical room (12 top +
    // 36 circle + 8 bottom) to sit inset in the card's corner without
    // crowding. Cards shorter than this skip selection/the button
    // altogether - tapping them opens the schedule sheet directly instead.
    private let minHeightForInlineScheduleButton: CGFloat = 56

    private var iconOpacity: Double {
        colorScheme == .light ? 0.55 : 0.42
    }

    private func triggerPopInIfNeeded() {
        guard isHighlighted, pulsedEpoch != highlightEpoch else { return }
        pulsedEpoch = highlightEpoch
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45).delay(0.3)) {
            iconPulseScale = 1.35
        } completion: {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                iconPulseScale = 1.0
            }
        }
    }

    private var taskHeight: CGFloat {
        CGFloat(task.durationMinutes) / 60.0 * slotHeight - (taskVerticalPadding * 2)
    }

    /// The main ZStack's locked content height (card height minus the two
    /// 2pt spacers around it). Given explicitly to every conditional
    /// selection overlay (resize handles, schedule button) below so none of
    /// them can ask the ZStack for more room than this - that's what used
    /// to make the card grow, clip its bottom handle, and push its text
    /// down whenever a task got selected.
    private var contentHeight: CGFloat {
        taskHeight - (taskVerticalPadding * 2)
    }

    /// How much taller/shorter the card should look *right now*, while a
    /// resize drag is in progress - tracks the raw (unsnapped) finger
    /// translation 1:1 so the edge visibly follows the touch instead of
    /// only updating once the gesture ends. Clamped so the card can't
    /// visually collapse past the minimum duration.
    private var liveHeightDelta: CGFloat {
        guard let mode = activeResizeMode else { return 0 }
        let rawDelta = mode == .top ? -liveResizeOffset : liveResizeOffset
        let minContentHeight = CGFloat(minDurationMinutes) / 60.0 * slotHeight - (taskVerticalPadding * 4)
        return max(rawDelta, minContentHeight - contentHeight)
    }

    /// Vertical shift applied while dragging the top handle, so the top
    /// edge moves with the finger while the bottom edge stays put (the
    /// bottom handle needs no shift - it grows downward in place).
    private var liveOffsetY: CGFloat {
        activeResizeMode == .top ? -liveHeightDelta : 0
    }

    private var liveContentHeight: CGFloat { contentHeight + liveHeightDelta }
    private var liveTaskHeight: CGFloat { taskHeight + liveHeightDelta }

    /// The clock button that opens the schedule sheet. Shared between its
    /// two placements: inset in the card's corner (tall cards) and floating
    /// above the card (short cards - see `minHeightForInlineScheduleButton`).
    private var scheduleButton: some View {
        // .buttonStyle(.glass) is iOS 26+ only; the app's deployment target
        // is 17.6, so pre-26 devices fall back to a plain material circle.
        Group {
            if #available(iOS 26.0, *) {
                Button(action: {
                    showScheduleSheet = true
                }) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.primary)
                        .padding(6)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            } else {
                Button(action: {
                    showScheduleSheet = true
                }) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.primary)
                        .padding(6)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
        }
    }

    private var taskFontSize: CGFloat {
        let duration = task.durationMinutes
        let baseSize: CGFloat = 14

        switch duration {
        case ..<75: // ~1h bucket
            return baseSize // 1x
        case ..<135: // ~2h bucket
            return baseSize * 1.25 // 1.25x
        case ..<195: // ~3h bucket
            return baseSize * 1.5 // 1.5x
        default: // 4h+ bucket
            return baseSize * 2.0 // 2x
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 2)

            // Main task content
            ZStack {
                HStack(alignment: .center, spacing: 4) {
                    Text(task.name)
                        .font(.system(size: taskFontSize, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.92))
                    if task.notifyEnabled && !isReadOnly {
                        Image(systemName: "bell")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.black.opacity(0.45))
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)

                // Top resize handle (inside the card)
                if isSelected {
                    VStack {
                        ResizeHandle(position: .top)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                                    .onChanged { value in
                                        activeResizeMode = .top
                                        liveResizeOffset = value.translation.height
                                    }
                                    .onEnded { value in
                                        withAnimation(.easeOut(duration: 0.15)) {
                                            applyResize(mode: .top, offset: value.translation.height)
                                            activeResizeMode = nil
                                        }
                                    }
                            )
                            .overlay(alignment: .top) {
                                if activeResizeMode == .top {
                                    TimeBadge(text: liveBadgeText)
                                        .offset(y: -28)
                                        .transition(.opacity)
                                }
                            }
                        Spacer()
                    }
                    .frame(height: liveContentHeight)
                }

                // Bottom resize handle (inside the card)
                if isSelected {
                    VStack {
                        Spacer()
                        ResizeHandle(position: .bottom)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                                    .onChanged { value in
                                        activeResizeMode = .bottom
                                        liveResizeOffset = value.translation.height
                                    }
                                    .onEnded { value in
                                        withAnimation(.easeOut(duration: 0.15)) {
                                            applyResize(mode: .bottom, offset: value.translation.height)
                                            activeResizeMode = nil
                                        }
                                    }
                            )
                            .overlay(alignment: .bottom) {
                                if activeResizeMode == .bottom {
                                    TimeBadge(text: liveBadgeText)
                                        .offset(y: 28)
                                        .transition(.opacity)
                                }
                            }
                    }
                    .frame(height: liveContentHeight)
                }

                // Schedule button (edit start/end time + delete, only when
                // selected - short tasks never reach this state, see
                // onTapGesture below)
                if isSelected {
                    VStack {
                        HStack {
                            Spacer()
                            scheduleButton
                                .padding(.horizontal, 8)
                                .padding(.top, 12)
                                .padding(.bottom, 8)
                        }
                        Spacer()
                    }
                    .frame(height: liveContentHeight)
                }
            }
            .animation(.easeOut(duration: 0.12), value: activeResizeMode)
            // Every selection overlay above is already pinned to
            // contentHeight, so this never has to resolve a size conflict -
            // it's just the explicit frame the background below fills.
            .frame(height: liveContentHeight)
            .clipped()
            .background(
                ZStack {
                    // Base color with transparency for glass effect
                    Color(hex: task.color)
                        .opacity(0.75)

                    // Watermark icon embedded in the background
                    if let icon = task.icon {
                        GeometryReader { geo in
                            let iconSize = min(min(geo.size.width, geo.size.height) * 0.68, 59)
                            let baseSize: CGFloat = 41
                            let leftShift = max(0, iconSize - baseSize) * 0.5

                            Image(systemName: icon)
                                .font(.system(size: iconSize, weight: .bold))
                                .foregroundStyle(.white.opacity(iconOpacity))
                                .rotationEffect(.degrees(-24))
                                .scaleEffect(isHighlighted ? iconPulseScale : 1.0)
                                .position(x: geo.size.width - 20 - leftShift, y: geo.size.height - 20)
                                .onAppear {
                                    triggerPopInIfNeeded()
                                }
                                .onChange(of: isHighlighted) { _, _ in
                                    triggerPopInIfNeeded()
                                }
                                .onChange(of: highlightEpoch) { _, _ in
                                    triggerPopInIfNeeded()
                                }
                        }
                    }

                    // Gradient overlay for depth
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.09),
                            Color.clear,
                            Color.black.opacity(0.1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Blur effect for frosted glass
                    Color(hex: task.color)
                        .opacity(0.2)
                        .blur(radius: 8)

                    // Liquid glass reflection - diagonal light streak (subtle)
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.0),
                                Color.white.opacity(0.12),
                                Color.white.opacity(0.18),
                                Color.white.opacity(0.09),
                                Color.white.opacity(0.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: geo.size.width * 0.35)
                        .blur(radius: 10)
                        .offset(x: geo.size.width * 0.1, y: -geo.size.height * 0.05)
                        .blendMode(.overlay)
                    }
                }
            )
            .cornerRadius(12)
            .overlay(
                // Main border with gradient
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isSelected ? 0.6 : 0.3),
                                Color.white.opacity(isSelected ? 0.3 : 0.15)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isSelected ? 2 : 1.5
                    )
            )
            .overlay(
                // Inner glow for glass effect
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.15),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .blur(radius: 0.5)
            )
            .shadow(color: Color(hex: task.color).opacity(0.25), radius: 8, x: 0, y: 4)
            .shadow(color: Color.white.opacity(0.08), radius: 2, x: 0, y: -1)
            .onTapGesture {
                guard !isReadOnly else { return }
                // Short tasks can't fit the inline schedule button/resize
                // handles cleanly, so skip selection entirely and jump
                // straight to the schedule sheet.
                if taskHeight < minHeightForInlineScheduleButton {
                    showScheduleSheet = true
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSelected.toggle()
                    }
                }
            }

            Spacer().frame(height: 2)
        }
        .frame(height: liveTaskHeight)
        // Prevents the selection UI (resize handles, delete button) from
        // visually growing the card taller than its real duration on very
        // short tasks, where those controls would otherwise want more space
        // than the card's actual height - that would misrepresent the time span.
        // Uses a rounded clip shape (matching the card's own corner radius)
        // rather than a plain rectangular .clipped() - a rectangular clip
        // slices off the rounded corners whenever the selection UI pushes
        // content flush against the frame's edge, making the card look
        // square right at the moment it's tapped.
        .clipShape(RoundedRectangle(cornerRadius: 12))
        // Shifts the whole card while the top handle is being dragged, so
        // the bottom edge stays anchored and only the top edge (and the
        // handle on it) tracks the finger - see liveOffsetY.
        .offset(y: liveOffsetY)
        .dropInEffect(dropEffect)
        .deleteOutEffect(isDeleting ? deleteEffect : nil, color: Color(hex: task.color))
        .padding(.leading, 73) // Time label width (60) + spacing (12) + divider (1)
        .padding(.trailing, 8)
        .opacity(isDeleting && deleteEffect == .shatter ? 0.0 : 1.0)
        .overlay {
            if isDeleting && deleteEffect == .shatter {
                ShatterView(task: task, taskHeight: taskHeight)
            }
        }
        .onChange(of: isBulkDeleting) { _, newValue in
            if newValue {
                deleteEffect = bulkDeleteEffect
                isDeleting = true
            }
        }
        .onChange(of: showScheduleSheet) { _, isShowing in
            // Once the schedule sheet closes (Save or Cancel - both just
            // dismiss it), deselect the task so its resize handles disappear
            // instead of lingering after the user is done editing.
            if !isShowing {
                isSelected = false
            }
        }
        .alert("taskedit.button.delete".localized, isPresented: $showDeleteAlert) {
            Button("delete.button.cancel".localized, role: .cancel) {}
            Button("delete.button.delete".localized, role: .destructive) {
                deleteTask()
            }
        } message: {
            Text("delete.confirmation.title".localized(with: task.name))
        }
        .sheet(isPresented: $showScheduleSheet) {
            TaskScheduleSheet(
                taskName: task.name,
                initialStartHour: task.startHour,
                initialStartMinute: task.startMinute,
                initialEndHour: task.endHour,
                initialEndMinute: task.endMinute,
                initialNotifyEnabled: task.notifyEnabled,
                isValidRange: { startHour, startMinute, endHour, endMinute in
                    isValidRange(startHour: startHour, startMinute: startMinute, endHour: endHour, endMinute: endMinute)
                },
                onSave: { startHour, startMinute, endHour, endMinute, notifyEnabled in
                    commitRange(startHour: startHour, startMinute: startMinute, endHour: endHour, endMinute: endMinute, notifyEnabled: notifyEnabled)
                },
                onDelete: {
                    showScheduleSheet = false
                    showDeleteAlert = true
                }
            )
        }
    }

    private func isValidRange(startHour: Int, startMinute: Int, endHour: Int, endMinute: Int) -> Bool {
        let start = startHour * 60 + startMinute
        let end = endHour * 60 + endMinute
        guard start >= 0, end <= 24 * 60, end - start >= minDurationMinutes else { return false }
        return canResize(newStartTotalMinutes: start, newEndTotalMinutes: end)
    }

    private func commitRange(startHour: Int, startMinute: Int, endHour: Int, endMinute: Int, notifyEnabled: Bool) {
        guard isValidRange(startHour: startHour, startMinute: startMinute, endHour: endHour, endMinute: endMinute) else { return }
        task.startHour = startHour
        task.startMinute = startMinute
        task.endHour = endHour
        task.endMinute = endMinute
        task.notifyEnabled = notifyEnabled
        NotificationScheduler.reschedule(for: task)
    }

    /// Snaps a drag offset to the nearest 15-minute step and clamps it against
    /// the opposite edge (respecting the minimum duration) and the day bounds.
    /// Shared by applyResize (commit) and liveBadgeText (live preview) so the
    /// two can never drift out of sync.
    private func previewTotalMinutes(mode: ResizeMode, offset: CGFloat) -> Int {
        let rawMinuteChange = Int(round(offset / slotHeight * 60))
        let minuteChange = Int(round(Double(rawMinuteChange) / Double(minuteStep))) * minuteStep

        switch mode {
        case .top:
            let candidate = task.startTotalMinutes + minuteChange
            let clamped = max(0, min(task.endTotalMinutes - minDurationMinutes, candidate))
            return (clamped / minuteStep) * minuteStep
        case .bottom:
            let candidate = task.endTotalMinutes + minuteChange
            let clamped = min(24 * 60, max(task.startTotalMinutes + minDurationMinutes, candidate))
            return (clamped / minuteStep) * minuteStep
        }
    }

    private func applyResize(mode: ResizeMode, offset: CGFloat) {
        let snapped = previewTotalMinutes(mode: mode, offset: offset)

        switch mode {
        case .top:
            if canResize(newStartTotalMinutes: snapped, newEndTotalMinutes: task.endTotalMinutes) {
                task.startHour = snapped / 60
                task.startMinute = snapped % 60
                NotificationScheduler.reschedule(for: task)
                print("Task resized: \(task.name) now starts at \(snapped / 60):\(snapped % 60)")
            } else {
                print("Cannot resize: would overlap with another task")
            }
        case .bottom:
            if canResize(newStartTotalMinutes: task.startTotalMinutes, newEndTotalMinutes: snapped) {
                task.endHour = snapped / 60
                task.endMinute = snapped % 60
                print("Task resized: \(task.name) now ends at \(snapped / 60):\(snapped % 60)")
            } else {
                print("Cannot resize: would overlap with another task")
            }
        }
    }

    /// Check if resizing to the new time range would cause a conflict with other tasks
    private func canResize(newStartTotalMinutes: Int, newEndTotalMinutes: Int) -> Bool {
        // Check if any other task overlaps with the proposed time range
        let hasConflict = allTasks.contains { otherTask in
            // Skip checking against self
            guard otherTask.id != task.id else { return false }

            // Two time ranges overlap if:
            // range1.start < range2.end AND range1.end > range2.start
            return newStartTotalMinutes < otherTask.endTotalMinutes && newEndTotalMinutes > otherTask.startTotalMinutes
        }

        return !hasConflict
    }

    /// Live time text shown in the floating badge while a resize drag is active.
    private var liveBadgeText: String {
        guard let mode = activeResizeMode else { return "" }
        let minutes = previewTotalMinutes(mode: mode, offset: liveResizeOffset)
        return themeManager.formattedTime(hour: minutes / 60, minute: minutes % 60)
    }

    private func deleteTask() {
        // Start the delete effect
        let effect = themeManager.animationsEnabled
            ? DeleteEffectStyle.next(shortestCardMinutes: task.durationMinutes)
            : .shatter
        deleteEffect = effect
        isDeleting = true

        // Perform actual deletion after the effect completes (for the shatter
        // effect: once all pieces have fallen all the way to bottom of screen)
        DispatchQueue.main.asyncAfter(deadline: .now() + effect.duration) {
            withAnimation(.easeOut(duration: 0.2)) {
                NotificationScheduler.cancel(for: task)
                modelContext.delete(task)
                print("Task deleted: \(task.name)")
            }
        }
    }
}

enum ResizeMode: Equatable {
    case top, bottom
}

/// Floating time readout shown next to a resize handle while dragging, so the
/// user can see exactly which 15-minute mark they're about to snap to.
struct TimeBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.75))
                    .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
            )
            .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
    }
}

/// Handle view for resizing tasks
struct ResizeHandle: View {
    let position: ResizeMode

    var body: some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.9),
                        Color.white.opacity(0.6)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 32, height: 3.5)
            .shadow(color: .white.opacity(0.3), radius: 2, x: 0, y: 0)
            // contentShape below gives this a generous 90x26 drag target
            // independent of layout size, so no vertical padding is needed
            // here - padding would only inflate the handle's real layout
            // height, forcing the selected card to visually grow. The target
            // is centered on the capsule horizontally and extends only
            // toward the card's interior, since the card clips (and so
            // hit-tests) anything beyond its own edge.
            .contentShape(Path(CGRect(x: -29, y: position == .top ? -3 : -22.5, width: 90, height: 26)))
    }
}

/// Current time indicator view
struct CurrentTimeIndicator: View {
    var body: some View {
        HStack(spacing: 0) {
            Spacer()
                .frame(width: 60) // Time label width

            // Chevron indicator
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.green)
                .shadow(color: .green.opacity(0.4), radius: 3, x: 0, y: 0)
                .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)

            Spacer()
        }
        .frame(height: 14)
        .offset(y: -7) // Center the icon's own bounding box on the hour line
    }
}

/// Dissolve effect view - task dissolves into pixels like dust
struct ShatterView: View {
    let task: DayTaskModel
    let taskHeight: CGFloat
    @State private var animate = false

    // Grid configuration - more pixels for dissolve effect
    private let columns = 12
    private let rows = 8

    var body: some View {
        GeometryReader { geometry in
            let pieceWidth = geometry.size.width / CGFloat(columns)
            let pieceHeight = taskHeight / CGFloat(rows)

            ForEach(0..<(columns * rows), id: \.self) { index in
                let column = index % columns
                let row = index / columns

                DissolvePiece(
                    task: task,
                    width: pieceWidth,
                    height: pieceHeight,
                    offsetX: CGFloat(column) * pieceWidth,
                    offsetY: CGFloat(row) * pieceHeight,
                    animate: animate
                )
            }
        }
        .frame(height: taskHeight)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) {
                animate = true
            }
        }
    }
}

/// Individual pixel piece for dissolve effect
struct DissolvePiece: View {
    let task: DayTaskModel
    let width: CGFloat
    let height: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat
    let animate: Bool

    // Random values for dissolve (computed once per piece)
    // Fall all the way to bottom of screen - like broken glass falling to the ground
    // Use HUGE value to guarantee pieces reach bottom regardless of task position in timeline
    private let randomY: CGFloat = CGFloat.random(in: 1200...2000) // Very far fall
    private let randomX: CGFloat = CGFloat.random(in: -50...50) // More horizontal drift
    private let randomDelay: Double = Double.random(in: 0...0.3) // Staggered dissolve
    private let randomDuration: Double = Double.random(in: 1.2...1.6) // Longer fall for gravity effect
    private let randomRotation: Double = Double.random(in: -90...90) // More tumbling as they fall

    var body: some View {
        Rectangle()
            .fill(
                Color(hex: task.color)
                    .opacity(0.85)
            )
            .frame(width: width - 0.5, height: height - 0.5)
            .overlay(
                // Sparkle effect on each pixel
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.4),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .cornerRadius(1)
            .shadow(color: Color(hex: task.color).opacity(0.6), radius: animate ? 0 : 2)
            .position(
                x: offsetX + width/2 + (animate ? randomX : 0),
                y: offsetY + height/2 + (animate ? randomY : 0)
            )
            .rotationEffect(.degrees(animate ? randomRotation : 0)) // Tumble as they fall
            .scaleEffect(animate ? 0.2 : 1.0) // Shrink more as they fall
            .opacity(animate ? 0.0 : 1.0)
            .blur(radius: animate ? 5 : 0) // More blur
            .animation(
                .easeIn(duration: randomDuration)
                    .delay(randomDelay),
                value: animate
            )
    }
}
