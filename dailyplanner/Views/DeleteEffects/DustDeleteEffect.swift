//
//  DustDeleteEffect.swift
//  dailyplanner
//

import SwiftUI

/// The card crumbles into dust cell by cell, starting on the left, and the
/// dust is blown away to the upper right.
struct DustDeleteEffect: ViewModifier {
    let isActive: Bool
    let color: Color
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(DustDissolve(progress: progress, color: color))
            .onAppear {
                guard isActive else { return }
                withAnimation(.linear(duration: DeleteEffectStyle.dust.animationDuration)) {
                    progress = 1
                }
                Task { @MainActor in
                    for strength in [0.3, 0.45, 0.6, 0.45, 0.3, 0.2] as [CGFloat] {
                        dropHaptic(.soft, intensity: strength)
                        try? await Task.sleep(for: .milliseconds(200))
                    }
                }
            }
    }
}

private struct DustDissolve: ViewModifier, Animatable {
    var progress: CGFloat
    let color: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private static let cell: CGFloat = 8
    /// Extra room around the card so the dust can leave its bounds.
    private static let reach: CGFloat = 160
    /// Share of the animation a single grain of dust lives for.
    private static let life: CGFloat = 0.38

    // The conditionals live inside mask/overlay, never around `content`, so
    // the card's view identity (and state) is the same before, during and
    // after the effect.
    func body(content: Content) -> some View {
        content
            .mask {
                if progress <= 0 {
                    Rectangle().padding(-60)
                } else {
                    cellMask
                }
            }
            .overlay {
                if progress > 0 {
                    dust.padding(-Self.reach)
                }
            }
    }

    private struct Grid {
        let columns: Int
        let rows: Int
        let cellWidth: CGFloat
        let cellHeight: CGFloat

        init(size: CGSize) {
            columns = max(1, Int(size.width / DustDissolve.cell))
            rows = max(1, Int(size.height / DustDissolve.cell))
            cellWidth = size.width / CGFloat(columns)
            cellHeight = size.height / CGFloat(rows)
        }
    }

    /// When a cell turns to dust: roughly left to right, with noise.
    private func threshold(index: Int, centerX: CGFloat, width: CGFloat) -> CGFloat {
        (1 - Self.life) * 0.62 * (centerX / width) + (1 - Self.life) * 0.38 * unitHash(index, 1)
    }

    private var cellMask: some View {
        Canvas { context, size in
            let grid = Grid(size: size)
            for row in 0..<grid.rows {
                for column in 0..<grid.columns {
                    let index = row * grid.columns + column
                    let centerX = (CGFloat(column) + 0.5) * grid.cellWidth
                    guard progress < threshold(index: index, centerX: centerX, width: size.width) else { continue }
                    let rect = CGRect(
                        x: CGFloat(column) * grid.cellWidth,
                        y: CGFloat(row) * grid.cellHeight,
                        width: grid.cellWidth + 0.5,
                        height: grid.cellHeight + 0.5
                    )
                    context.fill(Path(rect), with: .color(.black))
                }
            }
        }
    }

    private var dust: some View {
        Canvas { context, canvasSize in
            let size = CGSize(width: canvasSize.width - 2 * Self.reach, height: canvasSize.height - 2 * Self.reach)
            let grid = Grid(size: size)
            for row in 0..<grid.rows {
                for column in 0..<grid.columns {
                    let index = row * grid.columns + column
                    let centerX = (CGFloat(column) + 0.5) * grid.cellWidth
                    let centerY = (CGFloat(row) + 0.5) * grid.cellHeight
                    let start = threshold(index: index, centerX: centerX, width: size.width)
                    let age = (progress - start) / Self.life
                    guard age > 0, age < 1 else { continue }

                    let wind = 30 + 120 * unitHash(index, 2)
                    let lift = 15 + 90 * unitHash(index, 3)
                    let wobble = sin(age * 6 + unitHash(index, 4) * 6) * 6 * age
                    let x = Self.reach + centerX + age * wind
                    let y = Self.reach + centerY - age * lift + wobble

                    let side = Self.cell * (1 - 0.65 * age)
                    let rect = CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
                    let tint: Color = unitHash(index, 5) > 0.75 ? .white : color
                    context.fill(Path(rect), with: .color(tint.opacity(Double(1 - age) * 0.9)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
