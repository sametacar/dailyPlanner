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
