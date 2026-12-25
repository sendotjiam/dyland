import Foundation

/// One thing the collapsed island says for a few seconds by widening its right ear.
public struct Peek: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case needsInput, done, chargerConnected, chargerRemoved, lowBattery, hot, memoryLow, timerDone
    }

    public var kind: Kind
    /// A repository name, or a charge such as "78%" or "Low 20%".
    public var text: String
    /// A critical peek is shown even while a session is waiting on the user.
    public var isCritical: Bool

    public init(kind: Kind, text: String, isCritical: Bool = false) {
        self.kind = kind
        self.text = text
        self.isCritical = isCritical
    }

    /// The user's own timer running out. They asked for it, so it always shows.
    public static let timerDone = Peek(kind: .timerDone, text: "Timer done", isCritical: true)

    /// Seconds it stays up. The two that ask for action stay longer.
    public var hold: TimeInterval { kind == .needsInput || isCritical ? 3.2 : 2.4 }

    /// The same news in words, for VoiceOver.
    public var announcement: String {
        switch kind {
        case .needsInput: "\(text) needs input"
        case .done: "\(text) finished"
        case .chargerConnected: "Charger connected, \(text)"
        case .chargerRemoved: "On battery, \(text)"
        case .lowBattery: "Low battery, " + text.replacingOccurrences(of: "Low ", with: "")
        case .hot: "The Mac is running hot"
        case .memoryLow: "Memory is running low"
        case .timerDone: "Timer finished"
        }
    }
}

/// Turns successive session lists into peeks: a session that starts waiting on the user,
/// and a session that stops after a long stint of work.
public struct SessionWatch: Sendable {
    /// A shorter stint than this ends without a peek, so quick turns stay quiet.
    public static let longWork: TimeInterval = 120

    private var known: [String: (state: SessionState, workingSince: Date?)]?

    public init() {}

    /// Forget what was seen, so the next list is a baseline and fires nothing.
    public mutating func reset() {
        known = nil
    }

    /// Peeks for what changed since the last list, the one to leave showing last.
    /// A session that disappears fires nothing: an exit is not known to be a finish.
    public mutating func peeks(for sessions: [AgentSession], now: Date) -> [Peek] {
        var next: [String: (state: SessionState, workingSince: Date?)] = [:]
        var done: [Peek] = []
        var input: [Peek] = []
        for session in sessions {
            let before = known?[session.id]
            let stillWorking = before?.state == .working && session.state == .working
            next[session.id] = (session.state, session.state == .working ? (stillWorking ? before?.workingSince : now) : nil)
            guard known != nil, before?.state != session.state else { continue }
            if session.state == .needsInput {
                input.append(Peek(kind: .needsInput, text: session.primaryText))
            } else if session.state == .idle, let since = before?.workingSince,
                      now.timeIntervalSince(since) >= Self.longWork {
                done.append(Peek(kind: .done, text: session.primaryText))
            }
        }
        known = next
        return done + input
    }
}

/// What the Mac runs on and how much charge is left.
public struct PowerReading: Equatable, Sendable {
    public var onBattery: Bool
    public var percent: Int

    public init(onBattery: Bool, percent: Int) {
        self.onBattery = onBattery
        self.percent = percent
    }
}

public enum PowerRule {
    /// The peek for a change in power, if it is worth one: the charger going in or out,
    /// or the charge falling to 20% and to 10% on battery.
    public static func peek(from old: PowerReading?, to new: PowerReading) -> Peek? {
        guard let old else { return nil }
        if old.onBattery != new.onBattery {
            return Peek(kind: new.onBattery ? .chargerRemoved : .chargerConnected, text: "\(new.percent)%")
        }
        guard new.onBattery else { return nil }
        for threshold in [10, 20] where old.percent > threshold && new.percent <= threshold {
            return Peek(kind: .lowBattery, text: "Low \(new.percent)%", isCritical: threshold == 10)
        }
        return nil
    }
}

/// Decides which peek is showing. There is no queue: a new peek replaces the current one.
///
/// The host offers peeks with the current time and calls `tick` at `deadline`.
public struct PeekArbiter: Equatable, Sendable {
    public private(set) var current: Peek?
    /// When `tick` next needs to be called, if at all.
    public private(set) var deadline: TimeInterval?

    public init() {}

    /// - Parameters:
    ///   - inputWaiting: a session is waiting on the user. It owns the ear, so only another
    ///     session's request or a critical peek may show.
    ///   - enabled: the user's "Show Alerts" switch.
    ///   - cardOpen: the open card already shows everything a peek would say.
    public mutating func offer(_ peek: Peek, at now: TimeInterval, inputWaiting: Bool = false,
                               enabled: Bool = true, cardOpen: Bool = false) {
        guard enabled, !cardOpen else { return }
        guard !inputWaiting || peek.kind == .needsInput || peek.isCritical else { return }
        current = peek
        deadline = now + peek.hold
    }

    /// Takes the peek down once its hold has run out.
    public mutating func tick(at now: TimeInterval) {
        guard let deadline, now >= deadline else { return }
        clear()
    }

    public mutating func clear() {
        current = nil
        deadline = nil
    }
}
