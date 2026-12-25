import DylandCore
import SwiftUI

/// One session: monogram, repository over worktree or branch, state and elapsed time.
struct SessionRow: View {
    let session: AgentSession
    let now: Date
    /// Pointer position in the island's coordinate space, nil when it is elsewhere.
    let pointer: CGPoint?
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 0) {
                Text(session.agent.monogram)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(-0.3)
                    .foregroundStyle(session.agent.tint)
                    .frame(width: 22, height: 22)
                    .background(Tokens.badge, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Tokens.badgeStroke, lineWidth: 0.5))
                    .padding(.trailing, 10)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(session.primaryText)
                            .font(.system(size: 13, weight: .semibold))
                            .tracking(-0.15)
                            .foregroundStyle(Tokens.textPrimary)
                            .truncationMode(.tail)
                        if session.orcaSessionID != nil {
                            Text("· Orca")
                                .font(.system(size: 11))
                                .foregroundStyle(Tokens.textTertiary)
                                .fixedSize()
                        }
                    }
                    HStack(spacing: 6) {
                        Text(session.secondaryText)
                            .font(.system(size: 11.5, design: session.secondaryIsBranch ? .monospaced : .default))
                            .foregroundStyle(Tokens.textSecondary)
                            .truncationMode(.middle)
                        // Uncommitted and unpushed work. These keep their width; the name gives way.
                        ForEach(session.workLabels, id: \.self) { label in
                            Text(label)
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(Tokens.textTertiary)
                                .fixedSize()
                        }
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 5) {
                        StateGlyph(state: session.state)
                        Text(SessionPresentation.elapsed(since: session.startedAt ?? session.updatedAt, now: now))
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    Text(session.state.word)
                        .font(.system(size: 10.5, weight: .medium))
                        .tracking(0.1)
                        .foregroundStyle(session.state.color)
                }
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 58, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .frame(height: IslandLayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle(pointer: pointer))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.accessibilityLabel)
        .accessibilityAddTraits(.isButton)
    }
}

/// Highlights the row under the pointer and presses in on click.
///
/// The pointer comes from the panel's own tracking area: the panel never becomes the
/// active window, and SwiftUI's hover does not report in an inactive one.
struct RowButtonStyle: ButtonStyle {
    let pointer: CGPoint?
    var radius: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(GeometryReader { geometry in
                let hovered = pointer.map { geometry.frame(in: .named(IslandView.space)).contains($0) } ?? false
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(configuration.isPressed ? Tokens.rowPressed : hovered ? Tokens.rowHover : .clear)
            })
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
