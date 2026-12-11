//
//  PopDropEffect.swift
//  dailyplanner
//
//  Created by vili on 23.11.2026.
//

import SwiftUI

/// Makes a newly dropped task card pop in: it starts much smaller, slightly
/// tilted and transparent, then springs past its full size and settles into place.
/// The counterpart of the delete effects (see DeleteEffects/).
struct PopDropEffect: ViewModifier {
    /// Only cards that were just dropped play the effect; existing cards
    /// appearing (e.g. on launch or when switching days) stay still.
    let isActive: Bool
    @State private var isSettled = false

    func body(content: Content) -> some View {
        let isWaiting = isActive && !isSettled
        content
            .scaleEffect(isWaiting ? 0.35 : 1)
            .rotationEffect(.degrees(isWaiting ? -4 : 0))
            .opacity(isWaiting ? 0 : 1)
            .onAppear {
                guard isActive else { return }
                // Low damping gives the overshoot.
                withAnimation(.spring(response: 0.5, dampingFraction: 0.38).delay(dropEffectStartDelay)) {
                    isSettled = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + dropEffectStartDelay + 0.05) {
                    dropHaptic(.light)
                }
            }
    }
}
