import Foundation

/// One countdown timer. It is a start and an end on the wall clock, so it keeps time
/// through sleep and needs no ticking of its own.
public struct Countdown: Equatable, Sendable {
    public var endsAt: Date
    public var length: TimeInterval

    public init(minutes: Double, from start: Date) {
        length = minutes * 60
        endsAt = start.addingTimeInterval(length)
    }

    /// A moment before the start that is a whole number of minutes ahead of the end.
    /// A view that redraws every minute, or every second, counted from here does so
    /// exactly when a label changes.
    public var tickOrigin: Date {
        endsAt.addingTimeInterval(-(length / 60).rounded(.up) * 60)
    }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(now))
    }

    public func isDone(at now: Date) -> Bool { now >= endsAt }

    /// Share of the time still left, 1 at the start and 0 at the end.
    public func fraction(at now: Date) -> Double {
        length > 0 ? remaining(at: now) / length : 0
    }

    /// Whole seconds left, rounded up so a label never claims less time than there is.
    private func seconds(at now: Date) -> Int { Int(remaining(at: now).rounded(.up)) }

    /// True once the short label counts seconds.
    public func isLastMinute(at now: Date) -> Bool { seconds(at: now) < 60 }

    /// For the collapsed pill: whole minutes ("24m"), which change once a minute, and
    /// seconds only in the last minute ("45s").
    public func shortLabel(at now: Date) -> String {
        let left = seconds(at: now)
        return left < 60 ? "\(left)s" : "\((left + 59) / 60)m"
    }

    /// For the open card: "18:40".
    public func clockLabel(at now: Date) -> String {
        let left = seconds(at: now)
        return "\(left / 60):" + String(format: "%02d", left % 60)
    }
}
