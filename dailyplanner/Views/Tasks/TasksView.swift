//
//  TasksView.swift
//  dailyplanner
//
//  Created by vili on 22.01.2026.
//

import SwiftUI
import SwiftData

struct TasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager
    @Query private var tasks: [TaskModel]
    @Binding var isVisible: Bool
    @State private var showAddSheet = false
    @State private var isEditMode = false
    @State private var taskToEdit: TaskModel?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: { showAddSheet = true }) {
                    Image(systemName: "plus.circle")
                        .font(.title2)
                        .foregroundStyle(Color.dpPrimaryText)
                }
                .padding(.trailing, 8)

                if !tasks.isEmpty {
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            isEditMode.toggle()
                        }
                    }) {
                        Image(systemName: isEditMode ? "wrench.and.screwdriver.fill" : "wrench.and.screwdriver")
                            .font(.title2)
                            .foregroundStyle(isEditMode ? Color.cyan : Color.dpPrimaryText)
                    }
                }

                Spacer()
                Button(action: {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        isVisible.toggle()
                    }
                }) {
                    Image(systemName: "sidebar.right")
                        .font(.title3)
                        .foregroundStyle(Color.dpPrimaryText)
                }
            }
            .padding()
            .background(Color.dpAppBackground)

            Divider()

            // Tasks List - Draggable items
            if tasks.isEmpty {
                VStack {
                    Spacer()
                    Text("tasks.empty.message".localized)
                        .foregroundStyle(Color.gray)
                        .padding(8)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(tasks) { task in
                            TaskItem(
                                task: task,
                                isEditMode: isEditMode,
                                onEdit: {
                                    taskToEdit = task
                                }
                            )
                        }
                    }
                    .padding()
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            TaskAddSheetView()
                .environment(themeManager)
                .id(themeManager.language.rawValue)
        }
        .sheet(item: $taskToEdit) { task in
            TaskAddSheetView(taskToEdit: task)
                .environment(themeManager)
                .id(themeManager.language.rawValue)
        }
        .onChange(of: taskToEdit) { _, newValue in
            if newValue == nil {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    isEditMode = false
                }
            }
        }
    }
}

struct TaskItem: View {
    let task: TaskModel
    let isEditMode: Bool
    let onEdit: () -> Void

    /// In edit mode every card shows the same wrench-and-screwdriver as the
    /// header button (including cards without an icon of their own), to
    /// signal that tapping a card edits it.
    private var watermarkIcon: String? {
        isEditMode ? "wrench.and.screwdriver" : task.icon
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(task.name)
                .font(.system(.body, design: .default))
                .fontWeight(.semibold)
                .foregroundStyle(.black.opacity(0.74))
            if task.notifyEnabled {
                Image(systemName: "bell")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.45))
            }
            Spacer()
        }
        .padding()
        .background(
            ZStack {
                Color(hex: task.color)

                if let icon = watermarkIcon {
                    GeometryReader { geo in
                        Image(systemName: icon)
                            .font(.system(size: geo.size.height * 0.7, weight: .bold))
                            .foregroundStyle(.white.opacity(0.35))
                            .rotationEffect(.degrees(-12))
                            .position(x: geo.size.width - 20, y: geo.size.height * 0.5 + 8)
                            // New identity per symbol, so swapping the card's
                            // icon for the edit-mode one plays the transition.
                            .id(icon)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
            }
            // Slower than the header button's own toggle spring, so the icon
            // swap reads as a deliberate change rather than a flicker.
            .animation(.easeInOut(duration: 0.7), value: watermarkIcon)
        )
        .cornerRadius(8)
        .contentShape(Rectangle())
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            if isEditMode {
                onEdit()
            }
        }
        .draggable(TaskTransfer(
            id: task.id,
            name: task.name,
            desc: task.desc,
            color: task.color,
            icon: task.icon,
            notifyEnabled: task.notifyEnabled
        ))
    }
}

// #Preview {
//    TasksView()
// }
