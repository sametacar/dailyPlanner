//
//  DropInEffect.swift
//  dailyplanner
//
//  Created by vili on 23.11.2026.
//

import SwiftUI

/// Makes a newly dropped task card pop in: it starts slightly smaller and
/// transparent, then springs past its full size and settles into place.
/// The counterpart of ShatterView, which plays when a card is deleted.
struct DropInEffect: ViewModifier {
    /// Only cards that were just dropped play the effect; existing cards
    /// appearing (e.g. on launch or when switching days) stay still.
    let isActive: Bool
    @State private var isSettled = false

    func body(content: Content) -> some View {
        let isWaiting = isActive && !isSettled
        content
            .scaleEffect(isWaiting ? 0.6 : 1)
            .opacity(isWaiting ? 0 : 1)
            .onAppear {
                guard isActive else { return }
                // Delayed until the system's own drop animation (the drag
                // preview shrinking into place) is over, so the pop isn't
                // hidden underneath it. Low damping gives the overshoot.
                withAnimation(.spring(response: 0.45, dampingFraction: 0.5).delay(0.25)) {
                    isSettled = true
                }
            }
    }
}

extension View {
    func dropInEffect(isActive: Bool) -> some View {
        modifier(DropInEffect(isActive: isActive))
    }
}
