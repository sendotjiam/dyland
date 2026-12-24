import DylandCore
import Observation
import SwiftUI

/// What the island is showing. The controller changes it; the view draws it.
@MainActor @Observable
final class IslandModel {
    var notch = CGSize(width: 185, height: 32)
    var isExpanded = false
    var rightEarShown = false
    /// Left edge of the panel, relative to the notch. The island is drawn at its
    /// notch-relative position minus this, so it stays put when the panel is resized.
    var panelMinX: CGFloat = -IslandLayout.leftEar
    /// Pointer position in the view, nil when outside the panel.
    var pointer: CGPoint?
}

/// The island: a pill around the notch that opens into a card listing the sessions.
struct IslandView: View {
    static let space = "island"

    let model: IslandModel
    let store: SessionStore
    let metrics: MetricsStore
    let onBandClick: () -> Void
    let onSelect: (AgentSession) -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let expanded = model.isExpanded
        let sessions = store.sessions
        let shape = expanded
            ? IslandLayout.expanded(notch: model.notch, sessionCount: sessions.count,
                                    footer: IslandLayout.footerHeight)
            : IslandLayout.collapsed(notch: model.notch, rightEarShown: model.rightEarShown)
        let outline = IslandShape(radius: expanded ? 16 : 10)

        VStack(spacing: 0) {
            band(shape: shape, sessions: sessions, expanded: expanded)
            if expanded, !sessions.isEmpty {
                list(sessions)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if expanded {
                if sessions.isEmpty { Color.clear.frame(height: IslandLayout.emptySpacer) }
                MetricsView(metrics: metrics)
                    .transition(.opacity)
            }
        }
        .frame(width: shape.width, height: shape.height, alignment: .top)
        .background(Tokens.island)
        .clipShape(outline)
        .overlay(IslandShape(radius: outline.radius, open: true)
            .stroke(contrast == .increased ? Tokens.rimHighContrast : Tokens.rim, lineWidth: 1))
        .shadow(color: .black.opacity(expanded ? 0.55 : 0), radius: expanded ? 16 : 0, y: expanded ? 8 : 0)
        .offset(x: shape.minX - model.panelMinX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .coordinateSpace(name: Self.space)
        .ignoresSafeArea()
    }

    /// The strip level with the notch: the ears when collapsed, a summary when open.
    private func band(shape: CGRect, sessions: [AgentSession], expanded: Bool) -> some View {
        // Width of the strip right of the notch. Both labels are pinned to it, so the
        // wider one cannot push the other out of place.
        let zone = max(0, shape.maxX - model.notch.width)
        return HStack(spacing: 0) {
            // Left of the notch: the runner, 8 pt clear of the notch whether open or closed.
            // With Reduce Motion on, the CPU load as a number takes its place.
            Group {
                if reduceMotion {
                    Text("\(Int((metrics.cpu * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize()
                } else {
                    RunnerView(cadence: metrics.cadence)
                }
            }
            .padding(.trailing, 8)
            .frame(width: -shape.minX, alignment: .trailing)
            .accessibilityHidden(true)
            // The notch itself: nothing drawn here can be seen.
            Color.clear.frame(width: model.notch.width)
            ZStack {
                HStack(spacing: 5) {
                    if let state = SessionPresentation.rollup(sessions) {
                        StateGlyph(state: state)
                    }
                    Text(SessionPresentation.countLabel(sessions.count))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .tracking(-0.1)
                        .foregroundStyle(Tokens.textPrimary)
                }
                .fixedSize()
                .padding(.leading, 8)
                .frame(width: zone, alignment: .leading)
                .opacity(expanded || sessions.isEmpty ? 0 : 1)

                Text(SessionPresentation.summary(sessions))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Tokens.textTertiary)
                    .fixedSize()
                    .padding(.trailing, 14)
                    .frame(width: zone, alignment: .trailing)
                    .opacity(expanded ? 1 : 0)
            }
            .frame(width: zone)
            .clipped()
        }
        .frame(height: model.notch.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onBandClick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dyland, " + SessionPresentation.summary(sessions))
        .accessibilityAddTraits(.isButton)
    }

    private func list(_ sessions: [AgentSession]) -> some View {
        // Elapsed times are in whole minutes, so once a minute is often enough.
        TimelineView(.everyMinute) { timeline in
            ScrollView(.vertical) {
                VStack(spacing: IslandLayout.rowGap) {
                    ForEach(sessions) { session in
                        SessionRow(session: session, now: timeline.date, pointer: model.pointer) {
                            onSelect(session)
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            .contentMargins(.all, 0, for: .scrollContent)
            .frame(height: IslandLayout.listViewport(count: sessions.count))
            .padding(.top, IslandLayout.listTop)
            .padding(.bottom, IslandLayout.listBottom)
            .padding(.horizontal, IslandLayout.listSide)
        }
    }
}

/// The island's outline: square against the top of the screen, rounded below.
/// `open` leaves out the top edge, for a rim that should not draw along the screen edge.
struct IslandShape: Shape {
    var radius: CGFloat
    var open = false

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.minX + radius, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.maxY - radius), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        if !open { path.closeSubpath() }
        return path
    }
}
