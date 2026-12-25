import TinyCrewCore
import SwiftUI

/// The running timer. In the collapsed pill it is a ring that empties and whole minutes,
/// redrawn once a minute until the last one. In the open card it is a clock.
struct TimerLabel: View {
    let countdown: Countdown
    /// True in the open card: minutes and seconds, no ring.
    var clock = false

    var body: some View {
        TimelineView(.periodic(from: countdown.tickOrigin, by: 60)) { minute in
            // The half second covers a tick that lands a hair before the minute.
            if clock || countdown.remaining(at: minute.date) <= 60.5 {
                TimelineView(.periodic(from: countdown.tickOrigin, by: 1)) { second in
                    content(at: second.date)
                }
            } else {
                content(at: minute.date)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Timer, \(countdown.shortLabel(at: Date())) left")
    }

    @ViewBuilder private func content(at now: Date) -> some View {
        if clock {
            Text(countdown.clockLabel(at: now))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize()
        } else {
            let urgent = countdown.isLastMinute(at: now)
            HStack(spacing: 5) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.18), lineWidth: 1.5)
                    Circle().trim(from: 0, to: countdown.fraction(at: now))
                        .stroke(urgent ? SessionState.needsInput.color : Tokens.textSecondary,
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 7, height: 7)
                Text(countdown.shortLabel(at: now))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .tracking(-0.1)
                    .foregroundStyle(Tokens.textPrimary)
            }
            .fixedSize()
        }
    }
}
