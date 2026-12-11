//
//  DeleteEffectStyle.swift
//  dailyplanner
//

import SwiftUI

/// The exit effects a card can play when it's deleted. One is picked at
/// random per delete; each lives in its own file. `.shatter` is the original
/// ShatterView and is handled by the card itself.
enum DeleteEffectStyle: CaseIterable {
    case shatter, dust, balloon, glass, saber

    /// Seconds until the card is actually removed, i.e. how long the effect needs.
    var duration: Double {
        switch self {
        case .shatter: return 2.2
        case .dust: return 1.6
        case .balloon: return 1.7
        case .glass: return 2.4
        case .saber: return 1.9
        }
    }

    /// Length of the progress animation; leaves a short beat before removal.
    var animationDuration: Double { duration - 0.1 }

    private static var last: DeleteEffectStyle?

    /// Cards shorter than this (in minutes, i.e. points tall) are too small
    /// for the effects that need room.
    private static let smallCardMinutes = 45

    /// Effects that don't read well on a small card.
    private var needsRoom: Bool { self == .glass || self == .saber }

    /// Random effect that never repeats the previous one. `shortestCardMinutes`
    /// is the duration of the smallest card being deleted.
    static func next(shortestCardMinutes: Int) -> DeleteEffectStyle {
        let isSmall = shortestCardMinutes < smallCardMinutes
        let choices = allCases.filter { $0 != last && !(isSmall && $0.needsRoom) }
        let style = choices.randomElement() ?? .shatter
        last = style
        return style
    }
}

extension View {
    /// Plays `style` on a card that's being deleted; `nil` (or `.shatter`,
    /// which the card draws itself) leaves it alone. Only the active effect's
    /// modifier is applied, so a card at rest carries none of their masks and
    /// offscreen layers (those stop Liquid Glass buttons from rendering).
    @ViewBuilder
    func deleteOutEffect(_ style: DeleteEffectStyle?, color: Color) -> some View {
        switch style {
        case .dust: modifier(DustDeleteEffect(isActive: true, color: color))
        case .balloon: modifier(BalloonDeleteEffect(isActive: true, color: color))
        case .glass: modifier(GlassDeleteEffect(isActive: true, color: color))
        case .saber: modifier(SaberDeleteEffect(isActive: true))
        case .shatter, nil: self
        }
    }
}

/// 0...1 -> 0...1, slow at both ends.
func smoothstep(_ x: CGFloat) -> CGFloat {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
}

/// 0...1 -> 0...1, fast at first and settling.
func easeOutUnit(_ x: CGFloat) -> CGFloat {
    let t = min(max(x, 0), 1)
    return 1 - (1 - t) * (1 - t)
}

/// Deterministic pseudo-random 0...1 for an index, so an effect can derive
/// per-particle values on every frame without storing them.
func unitHash(_ index: Int, _ seed: Double) -> CGFloat {
    let value = sin(Double(index) * 12.9898 + seed * 78.233) * 43758.5453
    return CGFloat(value - value.rounded(.down))
}
