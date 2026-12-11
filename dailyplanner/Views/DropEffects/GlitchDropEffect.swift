//
//  GlitchDropEffect.swift
//  dailyplanner
//

import SwiftUI

/// The card flickers in like a broken signal: it jitters sideways, splits
/// into red/cyan fringes and gets crossed by bright scan bars before locking
/// onto its final frame.
struct GlitchDropEffect: ViewModifier {
    let isActive: Bool
    @State private var frame = 0
    @State private var isStarted = false

    private struct Frame {
        var dx: CGFloat
        var split: CGFloat
        var opacity: Double
        var hue: Double
        var bar: CGFloat   // vertical position of the scan bar (0...1), <0 = none
    }

    // Hand-tuned so the sequence reads as a glitch rather than random noise.
    private static let frames: [Frame] = [
        Frame(dx: -9, split: 6, opacity: 0.4, hue: 40, bar: 0.2),
        Frame(dx: 12, split: 9, opacity: 0.9, hue: -60, bar: 0.65),
        Frame(dx: -4, split: 4, opacity: 0.2, hue: 0, bar: -1),
        Frame(dx: 7, split: 10, opacity: 1, hue: 90, bar: 0.4),
        Frame(dx: -14, split: 7, opacity: 0.6, hue: -30, bar: 0.85),
        Frame(dx: 3, split: 3, opacity: 1, hue: 20, bar: -1),
        Frame(dx: -5, split: 5, opacity: 0.7, hue: 0, bar: 0.55),
        Frame(dx: 2, split: 2, opacity: 1, hue: 0, bar: -1),
    ]

    func body(content: Content) -> some View {
        let isGlitching = isActive && frame < Self.frames.count
        let f = isGlitching ? Self.frames[frame] : nil
        content
            .hueRotation(.degrees(f?.hue ?? 0))
            .shadow(color: .red.opacity(f == nil ? 0 : 0.9), radius: 0, x: -(f?.split ?? 0))
            .shadow(color: .cyan.opacity(f == nil ? 0 : 0.9), radius: 0, x: f?.split ?? 0)
            .overlay {
                if let bar = f?.bar, bar >= 0 {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(.white.opacity(0.55))
                            .frame(height: max(4, geo.size.height * 0.12))
                            .blendMode(.plusLighter)
                            .offset(y: geo.size.height * bar)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .allowsHitTesting(false)
                }
            }
            .offset(x: f?.dx ?? 0)
            .opacity(isActive && !isStarted ? 0 : (f?.opacity ?? 1))
            .task {
                guard isActive else { return }
                try? await Task.sleep(for: .seconds(dropEffectStartDelay))
                isStarted = true
                for index in Self.frames.indices {
                    frame = index
                    if index % 3 == 0 { dropHaptic(.rigid, intensity: 0.6) }
                    try? await Task.sleep(for: .milliseconds(60))
                }
                frame = Self.frames.count
            }
    }
}
