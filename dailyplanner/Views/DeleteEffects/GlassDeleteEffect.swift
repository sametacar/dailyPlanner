//
//  GlassDeleteEffect.swift
//  dailyplanner
//

import SwiftUI

/// A stone is thrown at the card from below left. It cracks where it lands,
/// then the card breaks into sharp glass shards that fly out from the hit and
/// fall away, the ones nearest the impact first.
struct GlassDeleteEffect: ViewModifier {
    let isActive: Bool
    let color: Color
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(GlassShatter(progress: progress, color: color))
            .onAppear {
                guard isActive else { return }
                let duration = DeleteEffectStyle.glass.animationDuration
                withAnimation(.linear(duration: duration)) {
                    progress = 1
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(duration * Double(GlassShatter.impactAt)))
                    dropHaptic(.heavy)
                    try? await Task.sleep(for: .seconds(duration * Double(GlassShatter.breakAt - GlassShatter.impactAt)))
                    dropHaptic(.rigid, intensity: 0.8)
                    for strength in [0.5, 0.35, 0.25, 0.2] as [CGFloat] {
                        try? await Task.sleep(for: .milliseconds(180))
                        dropHaptic(.light, intensity: strength)
                    }
                }
            }
    }
}

private struct GlassShatter: ViewModifier, Animatable {
    var progress: CGFloat
    let color: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// Progress at which the stone lands, and at which the first shard lets go.
    static let impactAt: CGFloat = 0.15
    static let breakAt: CGFloat = 0.25
    /// How long after `breakAt` the farthest shard lets go, and how long a shard takes to fall.
    private static let spread: CGFloat = 0.1
    private static let life: CGFloat = 0.55
    /// Room around the card for the stone and the falling shards.
    private static let reach: CGFloat = 160
    private static let fall: CGFloat = 1000

    private struct Shard {
        let index: Int
        let points: [CGPoint]
        let center: CGPoint
    }

    // The conditionals live inside mask/overlay, never around `content`, so
    // the card's view identity (and state) is the same before, during and
    // after the effect.
    func body(content: Content) -> some View {
        content
            .mask {
                if progress <= 0 {
                    Rectangle().padding(-60)
                } else {
                    shardMask
                }
            }
            .overlay {
                if progress > 0 {
                    effects.padding(EdgeInsets(top: -Self.reach, leading: -Self.reach, bottom: -Self.fall, trailing: -Self.reach))
                }
            }
    }

    // MARK: Geometry

    private static func impactPoint(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * 0.3, y: size.height * 0.7)
    }

    /// The card cut into irregular triangles (a jittered grid, each cell split in two).
    private static func shards(size: CGSize) -> [Shard] {
        let columns = max(4, Int((size.width / 30).rounded()))
        let rows = max(2, Int((size.height / 30).rounded()))
        let cellWidth = size.width / CGFloat(columns)
        let cellHeight = size.height / CGFloat(rows)

        func vertex(_ column: Int, _ row: Int) -> CGPoint {
            let seed = row * (columns + 1) + column
            var x = CGFloat(column) * cellWidth
            var y = CGFloat(row) * cellHeight
            if column > 0 && column < columns { x += (unitHash(seed, 1) - 0.5) * cellWidth * 0.7 }
            if row > 0 && row < rows { y += (unitHash(seed, 2) - 0.5) * cellHeight * 0.7 }
            return CGPoint(x: x, y: y)
        }

        var result: [Shard] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let a = vertex(column, row)
                let b = vertex(column + 1, row)
                let c = vertex(column + 1, row + 1)
                let d = vertex(column, row + 1)
                let cell = row * columns + column
                let triangles = unitHash(cell, 3) > 0.5 ? [[a, b, c], [a, c, d]] : [[a, b, d], [b, c, d]]
                for (offset, points) in triangles.enumerated() {
                    let center = CGPoint(
                        x: (points[0].x + points[1].x + points[2].x) / 3,
                        y: (points[0].y + points[1].y + points[2].y) / 3
                    )
                    result.append(Shard(index: cell * 2 + offset, points: points, center: center))
                }
            }
        }
        return result
    }

    /// When a shard lets go: the closer to the impact, the sooner.
    private static func start(of shard: Shard, size: CGSize) -> CGFloat {
        let impact = impactPoint(size)
        let distance = hypot(shard.center.x - impact.x, shard.center.y - impact.y)
        let far = hypot(size.width, size.height)
        return breakAt + spread * min(1, distance / far * 1.6) + 0.03 * unitHash(shard.index, 4)
    }

    private static func path(_ points: [CGPoint], around origin: CGPoint = .zero) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: points[0].x - origin.x, y: points[0].y - origin.y))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.x - origin.x, y: point.y - origin.y))
        }
        path.closeSubpath()
        return path
    }

    // MARK: Layers

    /// Keeps the card only where a shard hasn't let go yet.
    private var shardMask: some View {
        Canvas { context, size in
            for shard in Self.shards(size: size) where progress < Self.start(of: shard, size: size) {
                let path = Self.path(shard.points)
                context.fill(path, with: .color(.black))
                // Hides the hairline seams between neighbouring shards.
                context.stroke(path, with: .color(.black), lineWidth: 0.8)
            }
        }
    }

    private var effects: some View {
        Canvas { context, canvasSize in
            let size = CGSize(
                width: canvasSize.width - 2 * Self.reach,
                height: canvasSize.height - Self.reach - Self.fall
            )
            context.translateBy(x: Self.reach, y: Self.reach)
            let impact = Self.impactPoint(size)

            drawStone(in: &context, impact: impact)
            drawCracks(in: context, impact: impact, size: size)
            drawShards(in: context, impact: impact, size: size)
        }
        .allowsHitTesting(false)
    }

    private func drawStone(in context: inout GraphicsContext, impact: CGPoint) {
        if progress < Self.impactAt {
            let t = progress / Self.impactAt
            let from = CGPoint(x: impact.x - 90, y: impact.y + 420)
            let travel = t * t
            let position = CGPoint(
                x: from.x + (impact.x - from.x) * travel,
                y: from.y + (impact.y - from.y) * travel
            )
            // A short streak behind the stone.
            var trail = Path()
            trail.move(to: position)
            trail.addLine(to: CGPoint(
                x: position.x - (impact.x - from.x) * 0.035,
                y: position.y - (impact.y - from.y) * 0.035
            ))
            context.stroke(trail, with: .color(.gray.opacity(0.5)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            let stone = CGRect(x: position.x - 7, y: position.y - 7, width: 14, height: 14)
            context.fill(Path(ellipseIn: stone), with: .color(Color(white: 0.32)))
            context.fill(Path(ellipseIn: stone.insetBy(dx: 3.5, dy: 3.5).offsetBy(dx: -1.5, dy: -1.5)), with: .color(.white.opacity(0.3)))
        } else if progress < Self.impactAt + 0.06 {
            // Flash where it lands.
            let t = (progress - Self.impactAt) / 0.06
            let radius = 4 + 24 * t
            let flash = CGRect(x: impact.x - radius, y: impact.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: flash), with: .color(.white.opacity(0.7 * (1 - t))))
        }
    }

    private func drawCracks(in context: GraphicsContext, impact: CGPoint, size: CGSize) {
        guard progress >= Self.impactAt, progress < Self.breakAt + Self.spread else { return }
        let growth = min(1, (progress - Self.impactAt) / (Self.breakAt - Self.impactAt))
        let reach = hypot(size.width, size.height) * 0.7

        var cracks = context
        cracks.clip(to: Path(CGRect(origin: .zero, size: size)))

        var path = Path()
        let rays = 9
        for ray in 0..<rays {
            let angle = CGFloat(ray) / CGFloat(rays) * 2 * .pi + (unitHash(ray, 6) - 0.5) * 0.5
            let length = reach * (0.45 + 0.55 * unitHash(ray, 7)) * growth
            var point = impact
            path.move(to: point)
            for step in 1...3 {
                let along = length / 3
                let kink = (unitHash(ray * 3 + step, 8) - 0.5) * 0.7
                point = CGPoint(
                    x: point.x + cos(angle + kink) * along,
                    y: point.y + sin(angle + kink) * along
                )
                path.addLine(to: point)
            }
        }
        cracks.stroke(path, with: .color(.black.opacity(0.25)), lineWidth: 2.4)
        cracks.stroke(path, with: .color(.white.opacity(0.9)), lineWidth: 1.1)
    }

    private func drawShards(in context: GraphicsContext, impact: CGPoint, size: CGSize) {
        for shard in Self.shards(size: size) {
            let start = Self.start(of: shard, size: size)
            let age = (progress - start) / Self.life
            guard age > 0, age < 1 else { continue }

            // Flung away from the impact, then gravity takes over.
            var away = CGPoint(x: shard.center.x - impact.x, y: shard.center.y - impact.y)
            let length = max(1, hypot(away.x, away.y))
            away = CGPoint(x: away.x / length, y: away.y / length)
            let burst = easeOutUnit(age) * (30 + 60 * unitHash(shard.index, 9))
            let gravity = age * age * (450 + 450 * unitHash(shard.index, 10))
            let offset = CGPoint(x: away.x * burst, y: away.y * burst * 0.6 + gravity)

            var piece = context
            piece.opacity = Double(1 - smoothstep((age - 0.7) / 0.3))
            piece.translateBy(x: shard.center.x + offset.x, y: shard.center.y + offset.y)
            piece.rotate(by: .radians(Double((unitHash(shard.index, 11) - 0.5) * 4.4 * age)))

            let path = Self.path(shard.points, around: shard.center)
            piece.fill(path, with: .color(color.opacity(0.85)))
            piece.fill(path, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.35), .clear]),
                startPoint: .zero,
                endPoint: CGPoint(x: 18, y: 18)
            ))
            piece.stroke(path, with: .color(.white.opacity(0.55)), lineWidth: 0.8)
        }
    }
}
