import Foundation

/// Decides when the island is open, from pointer movement and clicks.
///
/// Hovering opens it after a short dwell, so sweeping past on the way to the menu bar does
/// not. Leaving closes it after a short grace period, so a brief slip does not. A click
/// opens it at once and pins it until it is dismissed.
///
/// The host feeds it events with the current time and calls `tick` at `deadline`.
public struct ExpandTrigger: Equatable, Sendable {
    public static let dwell: TimeInterval = 0.18
    public static let grace: TimeInterval = 0.16

    public private(set) var isExpanded = false
    public private(set) var isPinned = false
    private var enteredAt: TimeInterval?
    private var exitedAt: TimeInterval?

    public init() {}

    /// The pointer is inside the collapsed pill, or, when open, inside the card and its margin.
    public mutating func pointer(inside: Bool, at now: TimeInterval) {
        if isExpanded {
            exitedAt = inside || isPinned ? nil : (exitedAt ?? now)
        } else {
            enteredAt = inside ? (enteredAt ?? now) : nil
        }
    }

    /// When `tick` next needs to be called, if at all.
    public var deadline: TimeInterval? {
        if isExpanded { return exitedAt.map { $0 + Self.grace } }
        return enteredAt.map { $0 + Self.dwell }
    }

    /// Applies a dwell or grace period that has run out. `hoverAllowed` is false while
    /// something else owns the pointer, such as a pressed mouse button.
    public mutating func tick(at now: TimeInterval, hoverAllowed: Bool = true) {
        guard let deadline, now >= deadline else { return }
        if isExpanded {
            dismiss()
        } else if hoverAllowed {
            isExpanded = true
            enteredAt = nil
        } else {
            enteredAt = nil
        }
    }

    /// A click on the island: open now and stay open.
    public mutating func click() {
        isExpanded = true
        isPinned = true
        enteredAt = nil
        exitedAt = nil
    }

    /// Close now: a row was chosen, a click landed elsewhere, Escape, or the Space changed.
    public mutating func dismiss() {
        self = ExpandTrigger()
    }
}
