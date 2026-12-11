//
//  NotifyToggleSection.swift
//  dailyplanner
//

import SwiftUI
import UIKit

/// Form section with the "remind me at start time" switch. Shared by the task
/// editor (default for new placements) and the schedule sheet (per placement).
/// Turning it on asks for notification permission; if that is refused the
/// switch flips back and an alert points to Settings.
struct NotifyToggleSection: View {
    @Binding var isOn: Bool
    @State private var permissionDenied = false

    var body: some View {
        Section {
            Toggle("notify.toggle.title".localized, isOn: $isOn)
        }
        // iOS asks for permission only once, so after a refusal the only
        // way forward is the system Settings page.
        .alert("notify.denied.footer".localized, isPresented: $permissionDenied) {
            Button("taskadd.button.cancel".localized, role: .cancel) {}
            Button("notify.settings.button".localized) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        }
        .onChange(of: isOn) { _, newValue in
            guard newValue else { return }
            Task {
                if await !NotificationScheduler.requestAuthorizationIfNeeded() {
                    isOn = false
                    permissionDenied = true
                }
            }
        }
    }
}
