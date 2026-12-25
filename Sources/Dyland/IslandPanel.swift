import AppKit
import DylandCore
import SwiftUI

extension NSScreen {
    /// The notch of this screen, or nil if it has none.
    var notchRect: CGRect? {
        NotchGeometry.notchRect(screenFrame: frame, safeAreaTop: safeAreaInsets.top,
                                leftAreaWidth: auxiliaryTopLeftArea?.width ?? 0,
                                rightAreaWidth: auxiliaryTopRightArea?.width ?? 0)
    }
}

/// A borderless panel that floats over the menu bar and never activates the app.
final class IslandPanel: NSPanel {
    /// Set while the island is pinned open, so it can receive the Escape key.
    var allowsKey = false

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        // Above the menu bar, on every Space, and over fullscreen apps.
        level = .statusBar + 1
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { allowsKey }

    /// AppKit would otherwise push the window down out of the menu bar area.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// Hosts the SwiftUI island and reports where the pointer is.
final class IslandHostingView: NSHostingView<IslandView> {
    /// Called with the pointer position in this view (origin top left), or nil when it leaves.
    var onPointer: ((CGPoint?) -> Void)?
    /// Called for a click that lands on the panel; return false to let it be handled normally.
    var interceptClick: ((CGPoint) -> Bool)?

    /// The panel is never the active window, so every click is a "first" click.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self))
    }

    override func mouseEntered(with event: NSEvent) { report(event) }
    override func mouseMoved(with event: NSEvent) { report(event) }
    override func mouseExited(with event: NSEvent) { onPointer?(nil) }

    override func mouseDown(with event: NSEvent) {
        if interceptClick?(convert(event.locationInWindow, from: nil)) == true { return }
        super.mouseDown(with: event)
    }

    private func report(_ event: NSEvent) {
        onPointer?(convert(event.locationInWindow, from: nil))
    }
}

/// Owns the panel: keeps it on the notch, and opens and closes it.
@MainActor
final class IslandController {
    private let panel = IslandPanel()
    private let model = IslandModel()
    private let store: SessionStore
    private let metrics = MetricsStore()
    private let git = GitResolver()
    private var trigger = ExpandTrigger()
    private var notch: CGRect?
    /// True while the panel is sized for the open card, from the start of opening to the end of closing.
    private var panelIsLarge = false
    /// True while the panel is wide enough for the right ear, including while it slides.
    private var panelHasEar = false
    private var deadlineWork: DispatchWorkItem?
    /// True while the providers and samplers are running: only while the island can be seen.
    private var isRunning = false
    private var outsideClickMonitor: Any?
    private var escapeMonitor: Any?

    init(startExpanded: Bool = false, demo: Bool = false) {
        let git = git
        store = SessionStore(
            sources: demo ? [.init(DemoProvider(), collapsed: 30, expanded: 30)] : [
                .init(ClaudeCodeProvider(), collapsed: 5, expanded: 2),
                .init(CodexProvider(), collapsed: 5, expanded: 2),
                .init(ProcessProvider(), collapsed: 5, expanded: 2),
                .init(OrcaProvider(), collapsed: 30, expanded: 5),
            ],
            gitInfo: { await git.info(for: $0) })

        let view = IslandView(
            model: model, store: store, metrics: metrics,
            onBandClick: { [weak self] in self?.update { $0.click() } },
            onSelect: { [weak self] session in self?.select(session) })
        let hosting = IslandHostingView(rootView: view)
        hosting.sizingOptions = []
        hosting.onPointer = { [weak self] point in self?.pointerMoved(to: point) }
        hosting.interceptClick = { [weak self] point in self?.clickedOutsideCard(at: point) ?? false }
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Dyland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        hosting.menu = menu
        panel.contentView = hosting

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update { $0.dismiss() } }
        }

        // Nothing to show while the display sleeps, so do no work until it wakes.
        for (name, awake) in [(NSWorkspace.screensDidSleepNotification, false),
                              (NSWorkspace.screensDidWakeNotification, true)] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.setRunning(awake && self?.notch != nil) }
            }
        }

        observeSessions()
        place()
        if startExpanded { update { $0.click() } }
    }

    // MARK: Placement

    /// Finds the notch and puts the panel on it, or hides the panel when no display has one.
    private func place() {
        notch = NSScreen.screens.lazy.compactMap(\.notchRect).first
        guard let notch else {
            print("No notched display; island hidden")
            update { $0.dismiss() }
            panel.orderOut(nil)
            setRunning(false)
            return
        }
        model.notch = notch.size
        updatePanelFrame()
        print("Notch \(notch), island \(panel.frame)")
        panel.orderFrontRegardless()
        setRunning(true)
    }

    /// Starts or stops all polling and sampling. With the island out of sight (no notched
    /// display, or the display asleep) the app does nothing until it is needed again.
    private func setRunning(_ running: Bool) {
        guard running != isRunning else { return }
        isRunning = running
        if running {
            store.start(expanded: trigger.isExpanded)
            metrics.start(expanded: trigger.isExpanded)
        } else {
            store.stop()
            metrics.stop()
        }
    }

    private var cardRect: CGRect {
        IslandLayout.expanded(notch: model.notch, sessionCount: store.sessions.count,
                              footer: IslandLayout.footerHeight)
    }

    /// Sizes the panel for what it currently has to show. The frame changes in one step,
    /// never per animation frame: the island is drawn relative to `panelMinX`, so it stays
    /// where it is while the panel around it grows or shrinks.
    private func updatePanelFrame() {
        guard let notch else { return }
        let rect = panelIsLarge
            ? IslandLayout.panel(forCard: cardRect)
            : IslandLayout.collapsed(notch: model.notch, rightEarShown: panelHasEar)
        model.panelMinX = rect.minX
        panel.setFrame(IslandLayout.screenFrame(rect, notch: notch), display: false)
    }

    // MARK: Sessions

    /// Reacts to the session list changing: the right ear comes and goes with the sessions,
    /// and an open card changes height.
    private func observeSessions() {
        withObservationTracking {
            _ = store.sessions.count
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.sessionsChanged()
                self?.observeSessions()
            }
        }
    }

    private func sessionsChanged() {
        let hasSessions = !store.sessions.isEmpty
        if hasSessions, !model.rightEarShown {
            // Widen the panel first, then slide the ear out into the new room.
            panelHasEar = true
            updatePanelFrame()
            DispatchQueue.main.async { [self] in
                withAnimation(earAnimation) { model.rightEarShown = true }
            }
        } else if !hasSessions, model.rightEarShown {
            withAnimation(earAnimation, completionCriteria: .logicallyComplete) {
                model.rightEarShown = false
            } completion: { [self] in
                guard !model.rightEarShown else { return }
                panelHasEar = false
                updatePanelFrame()
            }
        } else {
            updatePanelFrame()
        }
    }

    private func select(_ session: AgentSession) {
        update { $0.dismiss() }
        Jump.to(session)
    }

    // MARK: Opening and closing

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var expandAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.28, dampingFraction: 0.86)
    }
    private var collapseAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.20, dampingFraction: 1.0)
    }
    private var earAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.92)
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func pointerMoved(to point: CGPoint?) {
        model.pointer = point
        // What counts as "inside" is the pill when closed, and the card plus a margin when open.
        let target = trigger.isExpanded
            ? cardRect.insetBy(dx: -IslandLayout.hoverMargin, dy: -IslandLayout.hoverMargin)
            : IslandLayout.collapsed(notch: model.notch, rightEarShown: model.rightEarShown)
        let inside = point.map { target.offsetBy(dx: -model.panelMinX, dy: 0).contains($0) } ?? false
        update { $0.pointer(inside: inside, at: now) }
    }

    /// A click on the transparent part of the panel, beside the open card, closes it.
    private func clickedOutsideCard(at point: CGPoint) -> Bool {
        guard trigger.isExpanded,
              !cardRect.offsetBy(dx: -model.panelMinX, dy: 0).contains(point) else { return false }
        update { $0.dismiss() }
        return true
    }

    /// Changes the trigger, then brings the island and the wake-up timer in line with it.
    private func update(_ change: (inout ExpandTrigger) -> Void) {
        let wasPinned = trigger.isPinned
        change(&trigger)

        deadlineWork?.cancel()
        deadlineWork = nil
        if let deadline = trigger.deadline {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                // A held mouse button means a drag or a menu is in progress: do not open over it.
                update { $0.tick(at: self.now, hoverAllowed: NSEvent.pressedMouseButtons == 0) }
            }
            deadlineWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, deadline - now), execute: work)
        }

        if trigger.isExpanded != model.isExpanded {
            trigger.isExpanded ? expand() : collapse()
        }
        if trigger.isPinned, !wasPinned {
            panel.allowsKey = true
            panel.makeKey()
        }
    }

    private func expand() {
        panelIsLarge = true
        updatePanelFrame()
        // Rows hold their places while the card is open, so one cannot move from under a click.
        store.freezeOrder = true
        metrics.start(expanded: true)
        Task {
            await git.invalidate()
            store.start(expanded: true)
        }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.update { $0.dismiss() } }
        }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { self?.update { $0.dismiss() } }
            return nil
        }
        // Grow the panel in this pass and start the animation in the next, so the island
        // is first drawn unchanged in the larger panel.
        DispatchQueue.main.async { [self] in
            guard trigger.isExpanded else { return }
            withAnimation(expandAnimation) { model.isExpanded = true }
        }
    }

    private func collapse() {
        [outsideClickMonitor, escapeMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        outsideClickMonitor = nil
        escapeMonitor = nil
        store.freezeOrder = false
        store.collapse()
        metrics.start(expanded: false)
        if panel.isKeyWindow {
            // Taking a key window off screen hands the keyboard back to the front app.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
        panel.allowsKey = false

        withAnimation(collapseAnimation, completionCriteria: .logicallyComplete) {
            model.isExpanded = false
        } completion: { [self] in
            // It may have been opened again while it was closing.
            guard !model.isExpanded, !trigger.isExpanded else { return }
            panelIsLarge = false
            updatePanelFrame()
        }
    }
}
