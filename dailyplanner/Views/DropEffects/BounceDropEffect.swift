//
//  BounceDropEffect.swift
//  dailyplanner
//

import SwiftUI

/// The card falls in diagonally from the upper right (where the task list is)
/// and bounces on its slot like a ball, squashing a little on every hit and
/// settling after one small bounce.
struct BounceDropEffect: ViewModifier {
    let isActive: Bool
    @State private var lift: CGFloat = 150
    /// Sideways distance still to cover; only the first fall comes in from the right.
    @State private var slide: CGFloat = 280
    @State private var squash: CGFloat = 0
    @State private var isVisible = false

    func body(content: Content) -> some View {
        let isWaiting = isActive && !isVisible
        content
            .scaleEffect(x: 1 + squash * 0.08, y: 1 - squash * 0.12, anchor: .bottom)
            .offset(x: isActive ? slide : 0, y: isActive ? -lift : 0)
            .opacity(isWaiting ? 0 : 1)
            .task {
                guard isActive else { return }
                await play()
            }
    }

    @MainActor
    private func play() async {
        try? await Task.sleep(for: .seconds(dropEffectStartDelay))
        isVisible = true

        // (height after the step, squash on arrival, duration, haptic strength)
        let steps: [(CGFloat, CGFloat, Double, CGFloat)] = [
            (0, 1, 0.30, 1.0),
            (14, 0, 0.1, 0),
            (0, 0.45, 0.1, 0.45),
        ]
        for (height, squashAmount, duration, haptic) in steps {
            let falling = height == 0
            withAnimation(falling ? .easeIn(duration: duration) : .easeOut(duration: duration)) {
                lift = height
                if falling { slide = 0 }
            }
            try? await Task.sleep(for: .seconds(duration))
            if haptic > 0 { dropHaptic(.medium, intensity: haptic) }
            withAnimation(.easeOut(duration: 0.07)) { squash = squashAmount }
            try? await Task.sleep(for: .seconds(0.04))
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { squash = 0 }
        }
    }
}
