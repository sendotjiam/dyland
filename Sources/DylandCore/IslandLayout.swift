import CoreGraphics
import Foundation

/// Sizes from the design spec, and the rectangles built from them.
///
/// Rectangles are relative to the notch: x = 0 is the notch's left edge, y = 0 is the top
/// of the screen and grows downward.
public enum IslandLayout {
    public static let leftEar: CGFloat = 36
    public static let rightEar: CGFloat = 44
    public static let cardWidth: CGFloat = 368
    public static let rowHeight: CGFloat = 42
    public static let rowGap: CGFloat = 2
    public static let listTop: CGFloat = 4
    public static let listBottom: CGFloat = 6
    public static let listSide: CGFloat = 8
    /// Height of the CPU and GPU strip at the foot of the open card.
    public static let footerHeight: CGFloat = 36
    /// Height of the card below the notch band when there are no sessions.
    public static let emptySpacer: CGFloat = 2
    /// How far outside the open card the pointer may stray before it counts as leaving.
    public static let hoverMargin: CGFloat = 12
    /// Transparent room around the open card for its shadow.
    static let shadowSide: CGFloat = 24
    static let shadowBottom: CGFloat = 32

    /// The collapsed pill: the notch, the left ear, and the right ear when there are sessions.
    public static func collapsed(notch: CGSize, rightEarShown: Bool) -> CGRect {
        CGRect(x: -leftEar, y: 0,
               width: leftEar + notch.width + (rightEarShown ? rightEar : 0), height: notch.height)
    }

    /// Height of the visible part of the session list: up to five rows, and with more than
    /// five, five and a half so the sixth peeks in and shows the list scrolls.
    public static func listViewport(count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        guard count <= 5 else { return 5 * rowHeight + 4 * rowGap + rowHeight / 2 }
        return CGFloat(count) * rowHeight + CGFloat(count - 1) * rowGap
    }

    /// The open card, centred on the notch. `footer` is the height of anything below the list.
    public static func expanded(notch: CGSize, sessionCount: Int, footer: CGFloat = 0) -> CGRect {
        let body = sessionCount == 0 ? emptySpacer : listTop + listViewport(count: sessionCount) + listBottom
        return CGRect(x: (notch.width - cardWidth) / 2, y: 0,
                      width: cardWidth, height: notch.height + body + footer)
    }

    /// The panel that holds an open card: the card plus room for its shadow.
    public static func panel(forCard card: CGRect) -> CGRect {
        CGRect(x: card.minX - shadowSide, y: 0,
               width: card.width + 2 * shadowSide, height: card.height + shadowBottom)
    }

    /// Converts a notch-relative rectangle to screen coordinates (origin bottom left).
    public static func screenFrame(_ rect: CGRect, notch: CGRect) -> CGRect {
        CGRect(x: notch.minX + rect.minX, y: notch.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
}
