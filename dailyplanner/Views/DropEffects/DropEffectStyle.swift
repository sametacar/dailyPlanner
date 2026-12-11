//
//  DropEffectStyle.swift
//  dailyplanner
//

import SwiftUI
import UIKit

/// The entrance effects a card can play when it's dropped onto the timeline.
/// One is picked at random per drop; each lives in its own file.
enum DropEffectStyle: CaseIterable {
    case pop, teleport, glitch, bounce

    private static var last: DropEffectStyle?

    /// Random effect that never repeats the previous one.
    static func next() -> DropEffectStyle {
        let choices = allCases.filter { $0 != last }
        let style = choices.randomElement() ?? .pop
        last = style
        return style
    }
}

extension View {
    /// Plays `style` on a freshly dropped card; `nil` leaves the card alone.
    /// Only the active effect's modifier is applied, so a card at rest carries
    /// none of their masks and offscreen layers (those stop Liquid Glass
    /// buttons from rendering).
    @ViewBuilder
    func dropInEffect(_ style: DropEffectStyle?) -> some View {
        switch style {
        case .pop: modifier(PopDropEffect(isActive: true))
        case .teleport: modifier(TeleportDropEffect(isActive: true))
        case .glitch: modifier(GlitchDropEffect(isActive: true))
        case .bounce: modifier(BounceDropEffect(isActive: true))
        case nil: self
        }
    }
}

/// Seconds to wait before an effect starts, so it isn't hidden underneath the
/// system's own drop animation (the drag preview shrinking into place).
let dropEffectStartDelay: Double = 0.25

func dropHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat = 1) {
    UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
}
