//
//  TeleportDropEffect.swift
//  dailyplanner
//

import SwiftUI

/// Star Trek style beam-in (TNG look): the card shimmers in at full size
/// through many thin flickering columns, with fine golden grain streaming
/// upward across it, and is tinted gold until it solidifies. No glints or
/// stars - just dense, tiny grain.
struct TeleportDropEffect: ViewModifier {
    let isActive: Bool
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(TeleportReveal(progress: isActive ? progress : 1))
            .task {
                guard isActive else { return }
                withAnimation(.easeInOut(duration: 1.15).delay(dropEffectStartDelay)) {
                    progress = 1
                }
                try? await Task.sleep(for: .seconds(dropEffectStartDelay))
                for strength in [0.3, 0.5, 0.4, 0.5, 0.8] as [CGFloat] {
                    dropHaptic(.soft, intensity: strength)
                    try? await Task.sleep(for: .milliseconds(220))
                }
            }
    }
}

/// Draws one frame of the beam-in for a given progress (0...1). Animatable,
/// so SwiftUI re-renders it on every frame of the progress animation.
struct TeleportReveal: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private static let columnCount = 64
    /// How much of the animation one column takes to build up.
    private static let columnSpan: CGFloat = 0.55

    /// Per column: when it starts materialising and its flicker phase.
    private static let columns: [(start: CGFloat, phase: CGFloat)] = (0..<columnCount).map { _ in
        (.random(in: 0...0.4), .random(in: 0...6.28))
    }

    /// Fine grain riding the leading edge of its column.
    private static let grains: [(column: Int, offset: CGFloat, speed: CGFloat, isWhite: Bool)] = (0..<360).map { _ in
        (.random(in: 0..<columnCount), .random(in: 0...1), .random(in: 0.8...2.2), Bool.random())
    }

    private static let gold = Color(red: 1.0, green: 0.82, blue: 0.4)

    // The conditionals live inside mask/overlay, never around `content`, so
    // the card's view identity (and state) is the same before, during and
    // after the effect.
    func body(content: Content) -> some View {
        content
            .brightness(0.25 * (1 - progress))
            .overlay { if progress < 1 { goldWash } }
            .mask {
                if progress >= 1 {
                    Rectangle().padding(-60)
                } else {
                    columnMask
                }
            }
            .overlay { if progress < 1 { grain } }
    }

    /// How built-up a column is (0 = not started, 1 = solid).
    private func local(_ column: Int) -> CGFloat {
        min(max((progress - Self.columns[column].start) / Self.columnSpan, 0), 1)
    }

    /// Thin vertical strips that fade in at full height, each flickering
    /// while it's still forming - the whole card shimmers into being.
    private var columnMask: some View {
        Canvas { context, size in
            let width = size.width / CGFloat(Self.columnCount)
            for index in 0..<Self.columnCount {
                let built = local(index)
                guard built > 0 else { continue }
                let flicker = built < 1
                    ? 0.35 + 0.65 * abs(sin(progress * 90 + Self.columns[index].phase))
                    : 1
                let rect = CGRect(
                    x: CGFloat(index) * width,
                    y: 0,
                    width: width + 0.5,
                    height: size.height
                )
                context.fill(Path(rect), with: .color(.black.opacity(built * flicker)))
            }
        }
    }

    /// The card reads as gold light while forming, then returns to its colors.
    private var goldWash: some View {
        Rectangle()
            .fill(Self.gold)
            .opacity(0.45 * (1 - progress))
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }

    /// Tiny upward-streaming grain over the whole card, strongest while a
    /// column is half-formed.
    private var grain: some View {
        Canvas { context, size in
            let width = size.width / CGFloat(Self.columnCount)
            for grain in Self.grains {
                let built = local(grain.column)
                guard built > 0, built < 1 else { continue }

                var drift = grain.offset - progress * grain.speed * 2
                drift -= drift.rounded(.down)
                let y = size.height * (1 - drift)

                let x = (CGFloat(grain.column) + 0.5) * width
                let envelope = min(built, 1 - built) * 2
                let edge = min(drift, 1 - drift) * 4
                let alpha = min(1, envelope) * min(1, edge)
                let rect = CGRect(x: x - 0.7, y: y, width: 1.4, height: 2.6)
                let color: Color = grain.isWhite ? .white : Self.gold
                context.fill(Path(rect), with: .color(color.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}
