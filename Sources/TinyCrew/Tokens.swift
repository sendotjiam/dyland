import AppKit
import TinyCrewCore
import SwiftUI

/// Colours and type from the design spec. The island is always black, in light and dark mode.
enum Tokens {
    static let island = Color.black
    static let rowHover = Color.white.opacity(0.08)
    static let rowPressed = Color.white.opacity(0.14)
    static let badge = Color.white.opacity(0.09)
    static let badgeStroke = Color.white.opacity(0.15)
    static let rim = Color.white.opacity(0.12)
    static let divider = Color.white.opacity(0.08)
    static let rimHighContrast = Color.white.opacity(0.26)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.46)
}

extension SessionState {
    var nsColor: NSColor {
        switch self {
        case .needsInput: NSColor(srgbRed: 1.0, green: 0.702, blue: 0.251, alpha: 1)    // #FFB340
        case .working: NSColor(srgbRed: 0.196, green: 0.843, blue: 0.294, alpha: 1)     // #32D74B
        case .live: NSColor(srgbRed: 0.820, green: 0.820, blue: 0.839, alpha: 1)        // #D1D1D6
        case .idle: NSColor(srgbRed: 0.596, green: 0.596, blue: 0.616, alpha: 1)        // #98989D
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}
