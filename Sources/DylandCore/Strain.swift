import Foundation

/// How hard the system says it is being pushed. Mirrors `ProcessInfo.ThermalState`.
public enum ThermalLevel: Int, Sendable, Comparable {
    case nominal, fair, serious, critical

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// The two reasons a Mac feels slow that a CPU percentage does not show: it is throttling
/// itself to cool down, or it is short of memory. Both come from the system as
/// notifications, so there is nothing to poll, and nothing to show when all is well.
public struct SystemStrain: Equatable, Sendable {
    public var thermal: ThermalLevel
    public var memoryLow: Bool

    public init(thermal: ThermalLevel = .nominal, memoryLow: Bool = false) {
        self.thermal = thermal
        self.memoryLow = memoryLow
    }

    /// From "serious" up the system reduces performance to shed heat.
    public var isHot: Bool { thermal >= .serious }

    /// One word for the open card's header, nil when all is well. Heat is named first.
    public var word: String? { isHot ? "Hot" : memoryLow ? "Memory" : nil }

    /// The same in a sentence, for VoiceOver.
    public var spoken: String? {
        switch (isHot, memoryLow) {
        case (true, true): "The Mac is running hot and memory is low"
        case (true, false): "The Mac is running hot"
        case (false, true): "Memory is low"
        case (false, false): nil
        }
    }
}

public enum StrainRule {
    /// The peek for strain that has just begun or got worse. Easing off is not news.
    public static func peek(from old: SystemStrain, to new: SystemStrain) -> Peek? {
        if new.isHot, new.thermal > old.thermal {
            return Peek(kind: .hot, text: "Running hot", isCritical: new.thermal == .critical)
        }
        if new.memoryLow, !old.memoryLow {
            return Peek(kind: .memoryLow, text: "Memory low")
        }
        return nil
    }
}
