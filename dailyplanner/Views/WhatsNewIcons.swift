//
//  WhatsNewIcons.swift
//  dailyplanner
//

import SwiftUI

/// Animated "Plan All 24 Hours" icon: the hours roll from 00 to 23 like a
/// slot machine while a little clock hand sweeps along with them.
/// Sized for the 50pt feature image column.
struct RollingClockIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Ever-increasing step count, so the hand keeps turning forward at the
    /// 23 → 00 wrap instead of spinning all the way back.
    @State private var step = 7

    private var hour: Int { step % 24 }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.white, lineWidth: 1.8)
                Capsule()
                    .fill(Color.white)
                    .frame(width: 1.8, height: 7.5)
                    .offset(y: -3.75)
                    .rotationEffect(.degrees(Double(step) * 30))
                Circle()
                    .fill(Color.white)
                    .frame(width: 3, height: 3)
            }
            .frame(width: 19, height: 19)

            Text(String(format: "%02d", hour))
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(step)))
        }
        .frame(width: 50, height: 54)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.purple.gradient)
        )
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                // Linger a bit longer on midnight so the full loop reads.
                try? await Task.sleep(for: .milliseconds(hour == 0 ? 1200 : 380))
                withAnimation(.snappy(duration: 0.3)) {
                    step += 1
                }
            }
        }
    }
}

/// Animated "Widget Follows Your Hours" icon: a mini widget whose task cards
/// scroll past a fixed red "now" line, from night-time tasks through the day
/// and back, looping seamlessly.
struct ScrollingWidgetIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isScrolling = false

    /// One full day of cards: night (indigo), daytime colors, then night again.
    private let cards: [(color: Color, height: CGFloat)] = [
        (.indigo, 9), (.blue, 6), (.orange, 10), (.green, 7), (.pink, 8), (.purple, 6)
    ]
    private let cardSpacing: CGFloat = 3
    private var cycleHeight: CGFloat {
        cards.reduce(0) { $0 + $1.height + cardSpacing }
    }

    var body: some View {
        ZStack {
            // The day drawn twice, so scrolling by exactly one cycle lands on
            // an identical frame and the repeat has no visible jump.
            VStack(spacing: cardSpacing) {
                ForEach(0..<cards.count * 2, id: \.self) { index in
                    let card = cards[index % cards.count]
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(card.color.gradient)
                        .frame(height: card.height)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .offset(y: isScrolling ? -cycleHeight / 2 : cycleHeight / 2)
            .frame(width: 50, height: 54, alignment: .center)

            // Hour ticks on the left, like the timeline's time column.
            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 4, height: 1.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 5)

            // Fixed current-time indicator.
            HStack(spacing: 0) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)
                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
            }
            .padding(.leading, 8)
        }
        .frame(width: 50, height: 54)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) {
                isScrolling = true
            }
        }
    }
}

/// Animated "Plan Tomorrow" icon: a tear-off calendar showing today's real
/// date flips its page up to reveal tomorrow underneath, then loops.
struct CalendarFlipIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipAngle: Double = 0
    @State private var frontOpacity: Double = 1

    private let today = Date()
    private var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
    }

    var body: some View {
        ZStack {
            page(for: tomorrow, color: .dpDayTomorrow)
            page(for: today, color: .accentColor)
                .rotation3DEffect(
                    .degrees(flipAngle),
                    axis: (x: 1, y: 0, z: 0),
                    anchor: .top,
                    perspective: 0.6
                )
                .opacity(frontOpacity)
        }
        .frame(width: 46, height: 52)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1500))
                // Tear today's page off upwards; at 90° it's edge-on, so it
                // can be hidden without a visible pop.
                withAnimation(.easeIn(duration: 0.45)) { flipAngle = 90 }
                try? await Task.sleep(for: .milliseconds(450))
                frontOpacity = 0

                try? await Task.sleep(for: .milliseconds(1800))
                // Put today's page back (invisible) and fade it in to restart.
                flipAngle = 0
                withAnimation(.easeOut(duration: 0.35)) { frontOpacity = 1 }
            }
        }
    }

    private func page(for date: Date, color: Color) -> some View {
        let locale = ThemeManager.shared.currentLocale
        return VStack(spacing: 0) {
            Text(date.formatted(.dateTime.month(.abbreviated).locale(locale)).uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .frame(height: 15)
                .background(color)
            Text(date.formatted(.dateTime.day().locale(locale)))
                .font(.system(size: 23, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }
}

/// Animated "Task Reminders" icon: a bell that swings like it is ringing,
/// settles, rests a moment, then rings again.
struct RingingBellIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    var body: some View {
        Image(systemName: "bell.fill")
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(.white)
            .rotationEffect(.degrees(angle), anchor: .top)
            .frame(width: 50, height: 54)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.orange.gradient)
            )
            .task {
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    for target in [32.0, -30, 26, -24, 18, -16, 10, -8, 4, 0] {
                        withAnimation(.easeInOut(duration: 0.11)) {
                            angle = target
                        }
                        try? await Task.sleep(for: .milliseconds(115))
                    }
                    try? await Task.sleep(for: .milliseconds(350))
                }
            }
    }
}

/// Animated "Easier Editing" icon: a timeline card whose bottom handle
/// stretches it taller and back, the way the resize handles do.
struct ResizeCardIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTall = false

    var body: some View {
        ZStack(alignment: .top) {
            // Hour ticks on the left, like the timeline's time column.
            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 4, height: 1.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 5)
            .padding(.top, 8)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.blue.gradient)
                .frame(width: 28, height: isTall ? 34 : 16)
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 12, height: 2.5)
                        .padding(.bottom, 3)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 7)
                .padding(.top, 8)
        }
        .frame(width: 50, height: 54, alignment: .top)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1000))
                withAnimation(.snappy(duration: 0.55)) {
                    isTall.toggle()
                }
            }
        }
    }
}

/// Animated "Visual Refinements" icon: a brush paints a happy little tree on
/// a small canvas - a bit of river, the trunk, then the leaves from the
/// bottom up - and a sparkle pops when it is done. The canvas then fades
/// clean and it paints again. Driven by one looping phase (0...1) so every
/// part stays in sync.
struct PaintCanvasIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Stroke {
        let from: CGPoint
        let to: CGPoint
        let width: CGFloat
        let color: Color
        var wave: CGFloat = 0
    }

    /// In painting order: river, trunk, then the leaf layers bottom-up, ending
    /// with a small pointed tip.
    private let strokes: [Stroke] = [
        Stroke(from: CGPoint(x: 10, y: 45), to: CGPoint(x: 40, y: 43), width: 4,
               color: Color(red: 0.50, green: 0.72, blue: 1.00), wave: 1.3),
        Stroke(from: CGPoint(x: 25, y: 34), to: CGPoint(x: 25, y: 41), width: 4.5,
               color: Color(red: 0.64, green: 0.46, blue: 0.36), wave: 0.6),
        Stroke(from: CGPoint(x: 13, y: 30), to: CGPoint(x: 37, y: 30), width: 6,
               color: Color(red: 0.30, green: 0.72, blue: 0.50), wave: 0.8),
        Stroke(from: CGPoint(x: 17, y: 23), to: CGPoint(x: 33, y: 23), width: 5.5,
               color: Color(red: 0.40, green: 0.80, blue: 0.55), wave: 0.8),
        Stroke(from: CGPoint(x: 21, y: 16), to: CGPoint(x: 29, y: 16), width: 5,
               color: Color(red: 0.55, green: 0.88, blue: 0.60), wave: 0.6),
        Stroke(from: CGPoint(x: 23.5, y: 10.5), to: CGPoint(x: 26.5, y: 10.5), width: 4,
               color: Color(red: 0.66, green: 0.92, blue: 0.68), wave: 0.3)
    ]
    private let cycleSeconds = 5.5
    private let strokeSpan = 0.10
    private let strokeStep = 0.125
    private let firstStart = 0.04

    private func start(_ i: Int) -> Double { firstStart + Double(i) * strokeStep }
    private var paintingEnd: Double { start(strokes.count - 1) + strokeSpan }

    private func progress(_ i: Int, at phase: Double) -> CGFloat {
        CGFloat(min(1, max(0, (phase - start(i)) / strokeSpan)))
    }

    /// A point along a stroke, bent a little to the side so it reads as a
    /// hand-painted line rather than a ruler line.
    private func point(_ stroke: Stroke, _ t: CGFloat) -> CGPoint {
        let dx = stroke.to.x - stroke.from.x
        let dy = stroke.to.y - stroke.from.y
        let length = max(1, hypot(dx, dy))
        let bend = stroke.wave * sin(t * .pi * 2)
        return CGPoint(
            x: stroke.from.x + dx * t - dy / length * bend,
            y: stroke.from.y + dy * t + dx / length * bend
        )
    }

    private func strokePath(_ stroke: Stroke) -> Path {
        Path { path in
            path.move(to: point(stroke, 0))
            for step in 1...20 {
                path.addLine(to: point(stroke, CGFloat(step) / 20))
            }
        }
    }

    /// Where the brush tip is: on the stroke being painted, gliding to the
    /// next one in the short gap between strokes.
    private func brushTip(at phase: Double) -> (point: CGPoint, color: Color, opacity: Double) {
        var index = 0
        for i in strokes.indices where phase >= start(i) { index = i }
        let p = progress(index, at: phase)
        var tip = point(strokes[index], p)
        if p >= 1, index + 1 < strokes.count {
            let end = start(index) + strokeSpan
            let gap = CGFloat(min(1, max(0, (phase - end) / (strokeStep - strokeSpan))))
            let next = point(strokes[index + 1], 0)
            tip = CGPoint(x: tip.x + (next.x - tip.x) * gap, y: tip.y + (next.y - tip.y) * gap)
        }
        // Visible while painting; slips away after the last stroke.
        let opacity = phase < firstStart ? 0 : (phase < paintingEnd ? 1 : max(0, 1 - (phase - paintingEnd) / 0.05))
        return (tip, strokes[index].color, opacity)
    }

    private func content(phase: Double) -> some View {
        // Canvas fades out at the end of the cycle.
        let fade = phase > 0.88 ? max(0, 1 - (phase - 0.88) / 0.12) : 1
        let brush = brushTip(at: phase)
        let wiggle = 9 * sin(phase * .pi * 2 * 14)
        // Sparkles pop in once the tree is finished.
        let pop = CGFloat(min(1, max(0, (phase - paintingEnd) / 0.06))) * fade

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white)
                .frame(width: 38, height: 42)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                .offset(x: 6, y: 6)

            ForEach(strokes.indices, id: \.self) { i in
                strokePath(strokes[i])
                    .trimmedPath(from: 0, to: progress(i, at: phase))
                    .stroke(strokes[i].color.gradient, style: StrokeStyle(lineWidth: strokes[i].width, lineCap: .round, lineJoin: .round))
                    .opacity(fade)
            }

            Image(systemName: "sparkle")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(red: 1.00, green: 0.80, blue: 0.30))
                .scaleEffect(pop)
                .rotationEffect(.degrees(Double(pop) * 25))
                .opacity(Double(pop))
                .position(x: 35, y: 13)

            Image(systemName: "sparkle")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(Color(red: 1.00, green: 0.80, blue: 0.30))
                .scaleEffect(pop)
                .rotationEffect(.degrees(Double(-pop) * 20))
                .opacity(Double(pop))
                .position(x: 14, y: 20)

            Image(systemName: "paintbrush.pointed.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(brush.color)
                .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                .rotationEffect(.degrees(wiggle), anchor: .bottomLeading)
                .position(x: brush.point.x + 7, y: brush.point.y - 7)
                .opacity(brush.opacity)
        }
        .frame(width: 50, height: 54, alignment: .topLeading)
    }

    var body: some View {
        Group {
            if reduceMotion {
                // Still life: the finished tree.
                content(phase: 0.86)
            } else {
                TimelineView(.animation) { context in
                    let seconds = context.date.timeIntervalSinceReferenceDate
                    content(phase: seconds.truncatingRemainder(dividingBy: cycleSeconds) / cycleSeconds)
                }
            }
        }
        .frame(width: 50, height: 54)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }
}

/// Animated "Drag & Drop Effects" icon: a small task card beams into its
/// slot the way the timeline's teleport effect does - building up in
/// shimmering columns with golden grain - holds, then beams in again.
struct BeamInIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 1

    var body: some View {
        ZStack {
            // Hour ticks on the left, like the timeline's time column.
            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 4, height: 1.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 5)

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.purple.gradient)
                .frame(width: 30, height: 26)
                .overlay {
                    Capsule()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 16, height: 3)
                }
                .modifier(TeleportReveal(progress: progress))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 6)
        }
        .frame(width: 50, height: 54)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { progress = 0 }
                try? await Task.sleep(for: .milliseconds(500))
                withAnimation(.easeInOut(duration: 1.15)) {
                    progress = 1
                }
                try? await Task.sleep(for: .milliseconds(2300))
            }
        }
    }
}
