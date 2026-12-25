import Foundation

/// Decides when Tiny Crew should hold the Mac awake: while an agent is working, and for a
/// short while after, so the gap between two turns does not let it sleep.
///
/// The host calls `update` whenever an input changes, and again at `deadline`.
public struct KeepAwakeRule: Equatable, Sendable {
    /// Seconds to stay awake after the last agent stops working.
    public static let linger: TimeInterval = 120
    /// On battery below this charge, sleep is allowed: a stuck session must not flatten it.
    public static let batteryFloor = 20

    public private(set) var isHolding = false
    /// When a hold with no agent working runs out, if one is pending.
    public private(set) var deadline: TimeInterval?

    public init() {}

    /// - Parameters:
    ///   - enabled: the user's switch.
    ///   - working: at least one session is mid-turn.
    ///   - power: nil on a Mac without a battery.
    /// - Returns: whether to hold the Mac awake now.
    @discardableResult
    public mutating func update(enabled: Bool, working: Bool, power: PowerReading?, at now: TimeInterval) -> Bool {
        let lowBattery = power.map { $0.onBattery && $0.percent < Self.batteryFloor } ?? false
        if !enabled || lowBattery {
            isHolding = false
            deadline = nil
        } else if working {
            isHolding = true
            deadline = nil
        } else if isHolding {
            if let deadline, now >= deadline {
                isHolding = false
                self.deadline = nil
            } else if deadline == nil {
                deadline = now + Self.linger
            }
        }
        return isHolding
    }
}
