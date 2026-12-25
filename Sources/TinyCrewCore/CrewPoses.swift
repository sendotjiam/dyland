import CoreGraphics
import Foundation

/// The crew: one small round creature per agent, drawn in code.
///
/// The agent decides the colour and what the creature wears on its head; the session's
/// state decides what it is doing. Original drawings, not any product's logo or mascot.
public enum CrewPoses {
    public static let size = CGSize(width: 26, height: 26)

    /// How many frames a state's loop has. One means it stands still.
    public static func frameCount(_ state: SessionState) -> Int {
        state == .live ? 1 : 4
    }

    /// Frames are stepped slowly on purpose: each one makes the window server recomposite.
    public static func framesPerSecond(_ state: SessionState) -> Double {
        switch state {
        case .needsInput: 4
        case .working: 5
        case .live: 1
        case .idle: 1.25
        }
    }

    /// One frame as an image, `scale` pixels per point.
    public static func image(agent: AgentKind, state: SessionState, frame: Int, scale: CGFloat = 2) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        Artist(context: context, tint: color(agent.tintHex)).draw(
            agent, state, frame: frame % frameCount(state))
        return context.makeImage()
    }

    static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension AgentKind {
    var tintHex: UInt32 {
        switch self {
        case .claudeCode: 0xF2B48A
        case .codex: 0x8FE3C0
        case .gemini: 0xA3B8FF
        case .opencode: 0xF4E3A1
        case .aider: 0xB5DD8B
        case .cursorAgent: 0xC9CDD6
        case .antigravity: 0xD9B3FC
        case .other: 0x8AD4FA
        }
    }
}

/// Draws one creature. The origin is at the bottom left.
private struct Artist {
    let context: CGContext
    let tint: CGColor
    let ink = CrewPoses.color(0x1C1C1E)
    let pale = CrewPoses.color(0xF2F2F7)

    func draw(_ agent: AgentKind, _ state: SessionState, frame: Int) {
        let up = frame % 2 == 1
        switch state {
        case .working:
            let lift: CGFloat = up ? 0.5 : 0
            body(agent, CGRect(x: 5, y: 2.5 + lift, width: 16, height: 14.5))
            eyes(y: 11.2 + lift)
            // A laptop seen from behind, with a paw on each side taking turns.
            fill(CGPath(roundedRect: CGRect(x: 7, y: 1, width: 12, height: 6.8),
                        cornerWidth: 1.4, cornerHeight: 1.4, transform: nil), CrewPoses.color(0x6E7079))
            dot(13, 4.4, 0.9, pale)
            dot(6.4, up ? 7.6 : 5.4, 1.8, tint)
            dot(19.6, up ? 5.4 : 7.6, 1.8, tint)
        case .needsInput:
            feet()
            // A raised paw, waving.
            let reach: [CGFloat] = [22.2, 23.4, 24.2, 23.4]
            line([CGPoint(x: 19.5, y: 9), CGPoint(x: reach[frame], y: 16)], tint, 3)
            body(agent, CGRect(x: 5, y: 2, width: 16, height: 15))
            eyes(y: 11)
            dot(13, 7.4, 1.3, ink)
        case .live:
            feet()
            body(agent, CGRect(x: 5, y: 2, width: 16, height: 15))
            eyes(y: 10.6)
            curve(from: CGPoint(x: 11.6, y: 8), to: CGPoint(x: 14.4, y: 8), dip: -1.6)
        case .idle:
            // Slumped and breathing, with a "z" drifting up.
            let breath: CGFloat = [0, 0.5, 1, 0.5][frame]
            // Dimmed as one layer, so overlapping parts do not show through each other.
            context.setAlpha(0.8)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            body(agent, CGRect(x: 3.5, y: 1, width: 18, height: 10 + breath))
            for x in [8.0, 14.0] {
                curve(from: CGPoint(x: x, y: 6.4), to: CGPoint(x: x + 3, y: 6.4), dip: -1.6)
            }
            let z = CGPoint(x: 21 + CGFloat(frame % 2) * 0.6, y: 14.5 + CGFloat(frame) * 1.6)
            line([z, CGPoint(x: z.x + 3, y: z.y), CGPoint(x: z.x, y: z.y - 3), CGPoint(x: z.x + 3, y: z.y - 3)],
                 pale, 1)
            context.endTransparencyLayer()
        }
    }

    /// The round body, and what this agent wears on top of it.
    private func body(_ agent: AgentKind, _ box: CGRect) {
        let top = box.maxY
        let mid = box.midX
        switch agent {
        case .claudeCode:       // round ears
            for x in [mid - 5, mid + 5] {
                dot(x, top - 0.8, 2.8, tint)
                dot(x, top - 0.6, 1.3, CrewPoses.color(0xC9764F))
            }
        case .codex:            // one antenna
            line([CGPoint(x: mid, y: top - 1), CGPoint(x: mid, y: top + 3.4)], tint, 1.4)
            dot(mid, top + 4.4, 1.7, pale)
        case .gemini:           // pointed ears
            for side in [-1.0, 1.0] {
                polygon([CGPoint(x: mid + side * 7.2, y: top - 5), CGPoint(x: mid + side * 6.6, y: top + 3.4),
                         CGPoint(x: mid + side * 1.4, y: top - 0.6)], tint)
            }
        case .aider:            // a sprout
            line([CGPoint(x: mid, y: top - 1), CGPoint(x: mid, y: top + 2.4)], CrewPoses.color(0x5FA845), 1.3)
            for side in [-1.0, 1.0] {
                let leaf = CGMutablePath()
                leaf.move(to: CGPoint(x: mid, y: top + 2))
                leaf.addQuadCurve(to: CGPoint(x: mid + side * 5, y: top + 4.6),
                                  control: CGPoint(x: mid + side * 1.4, y: top + 6))
                leaf.addQuadCurve(to: CGPoint(x: mid, y: top + 2),
                                  control: CGPoint(x: mid + side * 4.4, y: top + 1.2))
                fill(leaf, CrewPoses.color(0x5FA845))
            }
        case .antigravity:      // a halo, floating
            context.setStrokeColor(pale)
            context.setLineWidth(1.3)
            context.strokeEllipse(in: CGRect(x: mid - 4.6, y: top + 1.6, width: 9.2, height: 3.2))
        case .other:            // a tuft of hair
            for lean in [-2.6, 0, 2.6] {
                line([CGPoint(x: mid, y: top - 1), CGPoint(x: mid + lean, y: top + 2.6)], tint, 1.4)
            }
        case .opencode, .cursorAgent:
            break               // hats, drawn over the body below
        }

        let radius = min(box.width, box.height) / 2
        fill(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil), tint)

        switch agent {
        case .opencode:         // a cap with its brim to the right
            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: mid - 6, y: top - 2.6))
            cap.addCurve(to: CGPoint(x: mid + 6, y: top - 2.6),
                         control1: CGPoint(x: mid - 5, y: top + 4), control2: CGPoint(x: mid + 5, y: top + 4))
            cap.closeSubpath()
            fill(cap, CrewPoses.color(0xE0605A))
            line([CGPoint(x: mid + 2, y: top - 2.4), CGPoint(x: mid + 9, y: top - 2.4)], CrewPoses.color(0xE0605A), 1.6)
        case .cursorAgent:      // a party hat
            polygon([CGPoint(x: mid - 4.2, y: top - 1.4), CGPoint(x: mid + 4.2, y: top - 1.4),
                     CGPoint(x: mid, y: top + 5.6)], CrewPoses.color(0x6C8CFF))
            dot(mid, top + 5.6, 1.3, pale)
        default:
            break
        }
    }

    private func feet() {
        dot(9.8, 2, 1.9, tint)
        dot(16.2, 2, 1.9, tint)
    }

    private func eyes(y: CGFloat) {
        for x in [9.9, 16.1] as [CGFloat] {
            dot(x, y, 1.35, ink)
            dot(x + 0.45, y + 0.45, 0.45, pale)
        }
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func line(_ points: [CGPoint], _ color: CGColor, _ width: CGFloat) {
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.addLines(between: points)
        context.strokePath()
    }

    private func curve(from start: CGPoint, to end: CGPoint, dip: CGFloat) {
        context.setStrokeColor(ink)
        context.setLineWidth(1.1)
        context.move(to: start)
        context.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2, y: start.y + dip))
        context.strokePath()
    }

    private func polygon(_ points: [CGPoint], _ color: CGColor) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        fill(path, color)
    }

    private func fill(_ path: CGPath, _ color: CGColor) {
        context.setFillColor(color)
        context.addPath(path)
        context.fillPath()
    }
}
