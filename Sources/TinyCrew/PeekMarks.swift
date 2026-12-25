import AppKit
import TinyCrewCore
import SwiftUI

/// The 8 x 8 mark that leads a peek. Drawn in the same round-capped strokes as the idle
/// ring and the runner. White says what happened; amber is kept for what needs the user.
struct PeekMark: View {
    let kind: Peek.Kind

    var body: some View {
        switch kind {
        case .needsInput:
            StateGlyph(state: .needsInput)
        case .done, .timerDone:
            stroked(Polyline(points: [CGPoint(x: 1.2, y: 4.3), CGPoint(x: 3.3, y: 6.4), CGPoint(x: 6.9, y: 1.9)]),
                    width: 1.5, color: Tokens.textPrimary)
        case .chargerConnected:
            stroked(Polyline(points: [CGPoint(x: 4.8, y: 0.6), CGPoint(x: 2.0, y: 4.4),
                                      CGPoint(x: 6.0, y: 3.6), CGPoint(x: 3.2, y: 7.4)]),
                    width: 1.25, color: Tokens.textPrimary)
        case .chargerRemoved:
            stroked(BatteryOutline(), width: 1.2, color: Tokens.textPrimary)
        case .lowBattery:
            stroked(BatteryOutline(), width: 1.2, color: SessionState.needsInput.color)
        case .hot, .memoryLow:
            // A warning triangle, closed so its corners join.
            stroked(Polyline(points: [CGPoint(x: 4, y: 1.0), CGPoint(x: 7.3, y: 6.9),
                                      CGPoint(x: 0.7, y: 6.9), CGPoint(x: 4, y: 1.0)]),
                    width: 1.25, color: SessionState.needsInput.color)
        }
    }

    private func stroked(_ shape: some Shape, width: CGFloat, color: Color) -> some View {
        shape.stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            .frame(width: 8, height: 8)
    }
}

private struct Polyline: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }
}

/// A battery seen from the side: the body, and the terminal as a short stroke at its right.
private struct BatteryOutline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: CGRect(x: 0.6, y: 2.1, width: 5.8, height: 3.8), cornerRadius: 1.2)
        path.move(to: CGPoint(x: 7.4, y: 3.4))
        path.addLine(to: CGPoint(x: 7.4, y: 4.6))
        return path
    }
}

/// A peek as it sits in the right ear: its mark, then its text.
struct PeekLabel: View {
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    static let gap: CGFloat = 5

    let peek: Peek

    var body: some View {
        HStack(spacing: Self.gap) {
            PeekMark(kind: peek.kind)
            Text(peek.text)
                .font(Font(Self.font))
                .foregroundStyle(Tokens.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// Width the label wants, for sizing the ear before it is drawn.
    static func width(of peek: Peek) -> CGFloat {
        8 + gap + ceil((peek.text as NSString).size(withAttributes: [.font: font]).width)
    }
}
