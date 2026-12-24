import AppKit
import DylandCore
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

extension AgentKind {
    /// Tint of the monogram badge.
    var tint: Color {
        let hex: UInt32 = switch self {
        case .claudeCode: 0xF2C9A0
        case .codex: 0xA8E6CF
        case .gemini: 0xB4C5FF
        case .opencode: 0xE5E5EA
        case .aider: 0xC5E1A5
        case .cursorAgent: 0xD1D1D6
        case .antigravity: 0xE0C3FC
        case .other: 0x9CDCFE
        }
        return Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                     blue: Double(hex & 0xFF) / 255)
    }
}
