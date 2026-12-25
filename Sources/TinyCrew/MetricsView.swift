import TinyCrewCore
import SwiftUI

/// The strip at the foot of the open card: CPU and GPU load, each with the last minute as a sparkline.
struct MetricsView: View {
    let metrics: MetricsStore

    var body: some View {
        HStack(spacing: 0) {
            reading("CPU", value: metrics.cpu, history: metrics.cpuHistory)
            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1, height: 16)
            reading("GPU", value: metrics.gpu, history: metrics.gpuHistory)
                .padding(.leading, 12)
        }
        .padding(.horizontal, 12)
        .frame(height: IslandLayout.footerHeight)
        .overlay(alignment: .top) {
            Rectangle().fill(Tokens.divider).frame(height: 1)
        }
    }

    private func reading(_ label: String, value: Double?, history: MetricsHistory) -> some View {
        let percent = value.map { "\(Int(($0 * 100).rounded()))%" }
        return HStack(spacing: 0) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(Tokens.textTertiary)
                .padding(.trailing, 6)
            Text(percent ?? "–")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Tokens.textPrimary)
                .frame(width: 36, alignment: .leading)
                .padding(.trailing, 8)
            Sparkline(values: history.values, hot: (value ?? 0) >= 0.85)
                .frame(width: 60, height: 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + ", " + (percent ?? "not available"))
    }
}

/// A minute of readings from 0 to 1, one point per second, newest at the right edge.
/// A second with no reading breaks the line.
struct Sparkline: View {
    let values: [Double?]
    let hot: Bool

    var body: some View {
        Canvas { context, size in
            let color = hot ? SessionState.needsInput.color : Color.white
            let step = size.width / CGFloat(MetricsHistory.capacity - 1)
            // Half a line width of room at the top and bottom so the stroke is not clipped.
            let inset: CGFloat = 0.75
            func point(_ index: Int, _ value: Double) -> CGPoint {
                CGPoint(x: size.width - CGFloat(values.count - 1 - index) * step,
                        y: inset + (size.height - 2 * inset) * (1 - min(1, max(0, value))))
            }
            var runs: [[CGPoint]] = [[]]
            for (index, value) in values.enumerated() {
                if let value {
                    runs[runs.count - 1].append(point(index, value))
                } else if !runs[runs.count - 1].isEmpty {
                    runs.append([])
                }
            }
            for run in runs where run.count > 1 {
                var line = Path()
                line.addLines(run)
                var area = line
                area.addLine(to: CGPoint(x: run[run.count - 1].x, y: size.height))
                area.addLine(to: CGPoint(x: run[0].x, y: size.height))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(
                    Gradient(colors: [color.opacity(0.14), color.opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(color.opacity(hot ? 1 : 0.78)),
                               style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
