import TinyCrewCore
import SwiftUI

/// One line above the footer naming the ports local development servers listen on.
/// It is not drawn at all when there are none. A click opens the port in the browser.
struct PortStrip: View {
    let ports: [Int]
    /// Pointer position in the island's coordinate space, nil when it is elsewhere.
    let pointer: CGPoint?
    let onOpen: (Int) -> Void

    var body: some View {
        let chips = DevServers.chips(ports)
        HStack(spacing: 6) {
            Text("Ports")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Tokens.textTertiary)
                .padding(.trailing, 2)
            ForEach(chips.shown, id: \.self) { port in
                Button { onOpen(port) } label: {
                    Text(verbatim: ":\(port)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Tokens.textPrimary)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(Tokens.badge, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Tokens.badgeStroke, lineWidth: 0.5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowButtonStyle(pointer: pointer, radius: 5))
                .accessibilityLabel("Port \(port), open in browser")
            }
            if chips.more > 0 {
                Text("+\(chips.more)")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.textTertiary)
                    .accessibilityLabel("\(chips.more) more ports")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: IslandLayout.portStripHeight)
        .overlay(alignment: .top) {
            Rectangle().fill(Tokens.divider).frame(height: 1)
        }
    }
}
