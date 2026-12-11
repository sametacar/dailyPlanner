//
//  BalloonDeleteEffect.swift
//  dailyplanner
//

import SwiftUI

/// The card inflates like a balloon, wobbling, then pops: it vanishes in a
/// ring shockwave and a burst of shards in the card's color.
struct BalloonDeleteEffect: ViewModifier {
    let isActive: Bool
    let color: Color
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(BalloonPop(progress: progress, color: color))
            .onAppear {
                guard isActive else { return }
                let duration = DeleteEffectStyle.balloon.animationDuration
                withAnimation(.linear(duration: duration)) {
                    progress = 1
                }
                Task { @MainActor in
                    // Rising ticks while it inflates, then the pop.
                    let inflate = duration * Double(BalloonPop.popAt)
                    for strength in [0.15, 0.25, 0.35, 0.5, 0.65] as [CGFloat] {
                        dropHaptic(.light, intensity: strength)
                        try? await Task.sleep(for: .seconds(inflate / 5))
                    }
                    dropHaptic(.heavy)
                }
            }
    }
}

private struct BalloonPop: ViewModifier, Animatable {
    var progress: CGFloat
    let color: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// The moment (share of the animation) the balloon bursts.
    static let popAt: CGFloat = 0.65
    private static let reach: CGFloat = 160
    private static let shardCount = 30

    func body(content: Content) -> some View {
        let inflate = smoothstep(progress / Self.popAt)
        let popped = progress >= Self.popAt
        let wobble = sin(progress * 45) * 0.03 * inflate * inflate

        content
            .scaleEffect(popped ? 1 : 1 + 0.32 * inflate + wobble)
            .brightness(popped ? 0 : Double(0.2 * inflate))
            .opacity(popped ? 0 : 1)
            .overlay {
                if popped {
                    burst.padding(-Self.reach)
                }
            }
    }

    private var burst: some View {
        Canvas { context, canvasSize in
            let size = CGSize(width: canvasSize.width - 2 * Self.reach, height: canvasSize.height - 2 * Self.reach)
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let age = (progress - Self.popAt) / (1 - Self.popAt)
            let spread = easeOutUnit(age)

            // Shockwave ring.
            let radius = 20 + spread * max(size.width, size.height) * 0.45
            let ring = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(
                Path(ellipseIn: ring),
                with: .color(color.opacity(Double(1 - age) * 0.8)),
                lineWidth: max(0.5, 6 * (1 - age))
            )

            // Shards flying out from where they sat on the card.
            for index in 0..<Self.shardCount {
                let startX = center.x + (unitHash(index, 1) - 0.5) * size.width * 0.8
                let startY = center.y + (unitHash(index, 2) - 0.5) * size.height * 0.8
                var dx = startX - center.x
                var dy = startY - center.y
                let length = max(1, hypot(dx, dy))
                dx /= length
                dy /= length

                let travel = spread * (50 + 150 * unitHash(index, 3))
                let x = startX + dx * travel
                let y = startY + dy * travel + 80 * age * age
                let shardWidth = 6 + 7 * unitHash(index, 4)
                let shardHeight = 4 + 4 * unitHash(index, 5)

                var shard = context
                shard.translateBy(x: x, y: y)
                shard.rotate(by: .radians(Double(unitHash(index, 6)) * 6.28 + Double(age) * 5))
                let rect = CGRect(x: -shardWidth / 2, y: -shardHeight / 2, width: shardWidth, height: shardHeight)
                let tint: Color = unitHash(index, 7) > 0.8 ? .white : color
                shard.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(tint.opacity(Double(1 - age))))
            }
        }
        .allowsHitTesting(false)
    }
}
