//
//  SaberDeleteEffect.swift
//  dailyplanner
//

import SwiftUI

/// A big red lightsaber held by the viewer: its hilt is down at the bottom of
/// the screen, close to us, and the blade slashes up diagonally through the
/// card. The cut glows hot, then the two halves slide apart, tip over and fall away.
struct SaberDeleteEffect: ViewModifier {
    let isActive: Bool
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(SaberCut(progress: progress))
            .onAppear {
                guard isActive else { return }
                let duration = DeleteEffectStyle.saber.animationDuration
                withAnimation(.linear(duration: duration)) {
                    progress = 1
                }
                Task { @MainActor in
                    // Ignition, a hum while the blade cuts, then the clean break.
                    dropHaptic(.rigid, intensity: 0.5)
                    try? await Task.sleep(for: .seconds(duration * Double(SaberCut.igniteEnd)))
                    for _ in 0..<5 {
                        dropHaptic(.soft, intensity: 0.45)
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    dropHaptic(.heavy, intensity: 0.8)
                }
            }
    }
}

private struct SaberCut: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// Progress at which the blade is fully lit, and at which the cut is through.
    static let igniteEnd: CGFloat = 0.12
    static let cutEnd: CGFloat = 0.4
    private static let bladeLength: CGFloat = 560
    private static let gripLength: CGFloat = 150
    /// Room around the card for the blade and hilt, mostly below it.
    private static let insets = EdgeInsets(top: 300, leading: 420, bottom: 900, trailing: 420)

    /// The slash runs up and to the right, this far above horizontal;
    /// `normal` points off to one side of it (down and to the right).
    private static let angle: CGFloat = -0.6
    private static let direction = CGPoint(x: cos(angle), y: sin(angle))
    private static let normal = CGPoint(x: -sin(angle), y: cos(angle))
    /// From the blade's tip back toward the hilt, down at the viewer's hand.
    private static let toHilt = CGPoint(x: 0.25, y: 0.968)

    private static let blade = Color(red: 1.0, green: 0.18, blue: 0.15)
    private static let heat = Color(red: 1.0, green: 0.55, blue: 0.15)

    // Both halves are the same content, each masked to its side of the cut,
    // so the card looks whole until they move apart.
    func body(content: Content) -> some View {
        ZStack {
            half(of: content, side: 1)
            half(of: content, side: -1)
        }
        .allowsHitTesting(false)
        .overlay {
            if progress > 0 {
                bladeLayer.padding(EdgeInsets(top: -Self.insets.top, leading: -Self.insets.leading, bottom: -Self.insets.bottom, trailing: -Self.insets.trailing))
            }
        }
    }

    // MARK: Timing

    /// 0...1 along the cut, where the blade's tip is.
    private var tipFraction: CGFloat {
        smoothstep((progress - Self.igniteEnd) / (Self.cutEnd - Self.igniteEnd))
    }

    /// 0...1 for how far the halves have drifted apart and fallen.
    private var separation: CGFloat {
        min(max((progress - Self.cutEnd) / (1 - Self.cutEnd - 0.05), 0), 1)
    }

    /// How hot the cut still glows: full until it's through, then cooling.
    private var seamHeat: CGFloat {
        1 - 0.8 * min(max((progress - Self.cutEnd) / 0.5, 0), 1)
    }

    // MARK: Geometry

    private static func cut(in size: CGSize) -> (start: CGPoint, end: CGPoint) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // Far enough out that the blade enters and leaves the card entirely.
        let half = min((size.height / 2) / abs(sin(angle)), (size.width / 2) / cos(angle)) + 40
        return (
            CGPoint(x: center.x - direction.x * half, y: center.y - direction.y * half),
            CGPoint(x: center.x + direction.x * half, y: center.y + direction.y * half)
        )
    }

    /// Where the blade's tip is along the cut (`fraction` 0...1).
    private static func tip(in size: CGSize, fraction: CGFloat) -> CGPoint {
        let line = Self.cut(in: size)
        return CGPoint(
            x: line.start.x + (line.end.x - line.start.x) * fraction,
            y: line.start.y + (line.end.y - line.start.y) * fraction
        )
    }

    /// Everything on one side of the blade itself (the line through `tip` along
    /// the blade): `sign` 1 is the side the blade is moving toward, -1 where it's been.
    private static func bladeHalfPlane(at tip: CGPoint, sign: CGFloat) -> Path {
        let far: CGFloat = 3000
        let side = CGPoint(x: toHilt.y * sign * far, y: -toHilt.x * sign * far)
        let a = CGPoint(x: tip.x - toHilt.x * far, y: tip.y - toHilt.y * far)
        let b = CGPoint(x: tip.x + toHilt.x * far, y: tip.y + toHilt.y * far)
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: CGPoint(x: b.x + side.x, y: b.y + side.y))
        path.addLine(to: CGPoint(x: a.x + side.x, y: a.y + side.y))
        path.closeSubpath()
        return path
    }

    private static func halfPath(side: CGFloat, in size: CGSize) -> Path {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let far: CGFloat = 3000
        let a = CGPoint(x: center.x - direction.x * far, y: center.y - direction.y * far)
        let b = CGPoint(x: center.x + direction.x * far, y: center.y + direction.y * far)
        let c = CGPoint(x: b.x + normal.x * side * far, y: b.y + normal.y * side * far)
        let d = CGPoint(x: a.x + normal.x * side * far, y: a.y + normal.y * side * far)
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: c)
        path.addLine(to: d)
        path.closeSubpath()
        return path
    }

    // MARK: Halves

    private func half(of content: Content, side: CGFloat) -> some View {
        let apart = easeOutUnit(separation) * 50
        let gravity = separation * separation * (side > 0 ? 420 : 360)
        return content
            .overlay {
                if progress > Self.igniteEnd { seam }
            }
            .mask {
                Canvas { context, size in
                    let tip = Self.tip(in: size, fraction: tipFraction)
                    let own = Self.halfPath(side: side, in: size)
                    if side > 0 {
                        // This half also keeps everything the blade hasn't reached yet,
                        // so the card is a single piece (no seam) until it's actually cut.
                        context.fill(own, with: .color(.black))
                        context.fill(Self.bladeHalfPlane(at: tip, sign: 1), with: .color(.black))
                    } else {
                        var behind = context
                        behind.clip(to: Self.bladeHalfPlane(at: tip, sign: -1))
                        behind.fill(own, with: .color(.black))
                    }
                }
            }
            .rotationEffect(.radians(Double(side * 0.35 * separation)))
            .offset(
                x: Self.normal.x * side * apart,
                y: Self.normal.y * side * apart + gravity
            )
            .opacity(Double(1 - smoothstep((separation - 0.7) / 0.3)))
    }

    /// The glowing cut line behind the blade's tip, drawn on both halves.
    private var seam: some View {
        Canvas { context, size in
            let cut = Self.cut(in: size)
            let tip = CGPoint(
                x: cut.start.x + (cut.end.x - cut.start.x) * tipFraction,
                y: cut.start.y + (cut.end.y - cut.start.y) * tipFraction
            )
            var path = Path()
            path.move(to: cut.start)
            path.addLine(to: tip)
            let heat = Double(seamHeat)
            context.stroke(path, with: .color(Self.heat.opacity(0.9 * heat)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            context.stroke(path, with: .color(.white.opacity(0.9 * heat)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
    }

    // MARK: Blade

    private var bladeLayer: some View {
        Canvas { context, canvasSize in
            let size = CGSize(
                width: canvasSize.width - Self.insets.leading - Self.insets.trailing,
                height: canvasSize.height - Self.insets.top - Self.insets.bottom
            )
            context.translateBy(x: Self.insets.leading, y: Self.insets.top)

            let cut = Self.cut(in: size)
            let tip = CGPoint(
                x: cut.start.x + (cut.end.x - cut.start.x) * tipFraction,
                y: cut.start.y + (cut.end.y - cut.start.y) * tipFraction
            )
            let lit = smoothstep(progress / Self.igniteEnd) * (1 - smoothstep((progress - 0.42) / 0.1))
            guard lit > 0.01 else { return }

            // The hilt stays with the hand; the blade grows out of it when it ignites.
            let hilt = CGPoint(x: tip.x + Self.toHilt.x * Self.bladeLength, y: tip.y + Self.toHilt.y * Self.bladeLength)
            let litTip = CGPoint(
                x: hilt.x - Self.toHilt.x * Self.bladeLength * lit,
                y: hilt.y - Self.toHilt.y * Self.bladeLength * lit
            )
            let grip = CGPoint(x: hilt.x + Self.toHilt.x * Self.gripLength, y: hilt.y + Self.toHilt.y * Self.gripLength)

            var blade = Path()
            blade.move(to: hilt)
            blade.addLine(to: litTip)
            context.stroke(blade, with: .color(Self.blade.opacity(0.25)), style: StrokeStyle(lineWidth: 64, lineCap: .round))
            context.stroke(blade, with: .color(Self.blade.opacity(0.55)), style: StrokeStyle(lineWidth: 32, lineCap: .round))
            context.stroke(blade, with: .color(.white), style: StrokeStyle(lineWidth: 12, lineCap: .round))

            var handle = Path()
            handle.move(to: hilt)
            handle.addLine(to: grip)
            var gripContext = context
            gripContext.opacity = Double(min(1, lit * 3))
            gripContext.stroke(handle, with: .color(Color(white: 0.22)), style: StrokeStyle(lineWidth: 30, lineCap: .butt))
            gripContext.stroke(handle, with: .color(Color(white: 0.6)), style: StrokeStyle(lineWidth: 30, lineCap: .butt, dash: [6, 26]))
            // Emitter ring where the blade leaves the hilt.
            var ring = Path()
            ring.move(to: CGPoint(x: hilt.x - Self.toHilt.y * 18, y: hilt.y + Self.toHilt.x * 18))
            ring.addLine(to: CGPoint(x: hilt.x + Self.toHilt.y * 18, y: hilt.y - Self.toHilt.x * 18))
            gripContext.stroke(ring, with: .color(Color(white: 0.8)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        .allowsHitTesting(false)
    }
}
