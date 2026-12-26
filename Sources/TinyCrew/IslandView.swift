import TinyCrewCore
import Observation
import SwiftUI

/// What the island is showing. The controller changes it; the view draws it.
@MainActor @Observable
final class IslandModel {
    var notch = CGSize(width: 185, height: 32)
    var isExpanded = false
    /// Width of the ear right of the notch: 0 with no sessions, wider while a peek shows.
    var rightEar: CGFloat = 0
    /// The peek showing in the right ear, if any.
    var peek: Peek?
    /// True while Tiny Crew is holding the Mac awake for a working agent.
    var holdingAwake = false
    /// The running timer, if one was started.
    var countdown: Countdown?
    /// Heat and memory pressure, as the system reports them.
    var strain = SystemStrain()
    /// Ports that local development servers are listening on, lowest first.
    var ports: [Int] = []

    /// Height of everything below the session list in the open card.
    var footerHeight: CGFloat {
        IslandLayout.footerHeight + (ports.isEmpty ? 0 : IslandLayout.portStripHeight)
    }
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
    let onOpenPort: (Int) -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let expanded = model.isExpanded
        let sessions = store.sessions
        let shape = expanded
            ? IslandLayout.expanded(notch: model.notch, sessionCount: sessions.count,
                                    footer: model.footerHeight)
            : IslandLayout.collapsed(notch: model.notch, rightEar: model.rightEar)
        let outline = IslandShape(radius: expanded ? 16 : 10)

        VStack(spacing: 0) {
            band(shape: shape, sessions: sessions, expanded: expanded)
            if expanded, !sessions.isEmpty {
                list(sessions)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if expanded {
                if sessions.isEmpty { Color.clear.frame(height: IslandLayout.emptySpacer) }
                if !model.ports.isEmpty {
                    PortStrip(ports: model.ports, pointer: model.pointer, onOpen: onOpenPort)
                        .transition(.opacity)
                }
                MetricsView(metrics: metrics)
                    .transition(.opacity)
            }
        }
        .frame(width: shape.width, height: shape.height, alignment: .top)
        .background(Tokens.island)
        .clipShape(outline)
        // The open card has a rim to part it from dark windows. Collapsed, the island should
        // read as the notch itself, so it has one only with Increase Contrast on.
        .overlay(IslandShape(radius: outline.radius, open: true)
            .stroke(contrast == .increased ? Tokens.rimHighContrast : expanded ? Tokens.rim : .clear, lineWidth: 1))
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
        let peek = expanded ? nil : model.peek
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
            // In the open card's left wing: one amber word while the Mac is throttling for
            // heat or short of memory. Nothing at all when it is neither.
            .overlay(alignment: .leading) {
                if expanded, let countdown = model.countdown {
                    // A timer the user set takes the wing; a strain word still has its peek.
                    TimerLabel(countdown: countdown, clock: true)
                        .padding(.leading, 14)
                        .transition(.opacity)
                } else if expanded, let word = model.strain.word {
                    Text(word)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(SessionState.needsInput.color)
                        .fixedSize()
                        .padding(.leading, 14)
                        .transition(.opacity)
                }
            }
            .accessibilityHidden(true)
            // The notch itself: nothing drawn here can be seen.
            Color.clear.frame(width: model.notch.width)
            ZStack {
                HStack(spacing: Self.peekGap) {
                    // A session waiting on the user keeps its mark; a peek is added after it.
                    if !sessions.isEmpty, peek == nil || Self.peekIsAppended(peek, to: sessions) {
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
                    }
                    if let peek {
                        PeekLabel(peek: peek)
                            .id(peek)
                            .transition(peekTransition)
                    } else if sessions.isEmpty, let countdown = model.countdown {
                        // Sessions come first: the timer has the ear only when there are none.
                        TimerLabel(countdown: countdown)
                    }
                }
                .padding(.leading, IslandLayout.earLead)
                .padding(.trailing, IslandLayout.earTrail)
                .frame(width: zone, alignment: .leading)
                .opacity(expanded ? 0 : 1)

                HStack(spacing: 6) {
                    if model.holdingAwake {
                        // Steps back when the summary is asking for the user.
                        HoldMark()
                            .foregroundStyle(SessionPresentation.rollup(sessions) == .needsInput
                                ? Tokens.textTertiary : Tokens.textSecondary)
                    }
                    Text(SessionPresentation.summary(sessions))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Tokens.textTertiary)
                }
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
        .accessibilityLabel("Tiny Crew, " + SessionPresentation.summary(sessions)
            + (model.holdingAwake ? ", keeping the Mac awake" : "")
            + (model.strain.spoken.map { ". " + $0 } ?? ""))
        .accessibilityAddTraits(.isButton)
    }

    static let peekGap: CGFloat = 8

    /// True when the peek sits after the session mark and count, not in their place.
    static func peekIsAppended(_ peek: Peek?, to sessions: [AgentSession]) -> Bool {
        guard let peek else { return false }
        return peek.kind != .needsInput && SessionPresentation.rollup(sessions) == .needsInput
    }

    /// A peek comes out from behind the notch and goes back the same way.
    private var peekTransition: AnyTransition {
        guard !reduceMotion else { return .opacity.animation(.easeOut(duration: 0.15)) }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: -6)).animation(.easeOut(duration: 0.16).delay(0.045)),
            removal: .opacity.combined(with: .offset(x: -4)).animation(.easeIn(duration: 0.11)))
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

/// Shown in the open card's header while the Mac is being held awake: a ring around a dot,
/// in the stroke of the idle ring. No cup, no colour: it is a fact, not a request.
struct HoldMark: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(lineWidth: 1.25)
            Circle().frame(width: 2.5, height: 2.5)
        }
        .frame(width: 8, height: 8)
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
