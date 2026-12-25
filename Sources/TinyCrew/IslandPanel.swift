import AppKit
import TinyCrewCore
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
    /// Width of right ear the panel has room for. It leads the ear when that grows and
    /// follows it when that shrinks, so the panel is resized once per slide.
    private var panelEar: CGFloat = 0
    private var watch = SessionWatch()
    private var arbiter = PeekArbiter()
    private let power = PowerSource()
    private var lastPower: PowerReading?
    private let strain = StrainSource()
    private var peekWork: DispatchWorkItem?
    private var alertsAction: MenuAction?
    /// Looks for local servers while the card is open.
    private var portsTask: Task<Void, Never>?
    private let isDemo: Bool
    private var timerWork: DispatchWorkItem?
    private var timerActions: [MenuAction] = []
    private var cancelTimerItem: NSMenuItem?
    private var keepAwake = KeepAwakeRule()
    /// Held while the Mac is being kept awake; ending it lets idle sleep happen again.
    private var awakeToken: NSObjectProtocol?
    private var awakeWork: DispatchWorkItem?
    private var keepAwakeAction: MenuAction?
    private var deadlineWork: DispatchWorkItem?
    /// True while the providers and samplers are running: only while the island can be seen.
    private var isRunning = false
    private var outsideClickMonitor: Any?
    private var escapeMonitor: Any?

    /// The "Show Alerts" switch in the menu. On unless the user turned it off.
    private static let alertsKey = "showAlerts"
    private var alertsEnabled: Bool { UserDefaults.standard.object(forKey: Self.alertsKey) as? Bool ?? true }

    /// The "Keep Awake While Agents Work" switch in the menu. Off unless the user turned it on.
    private static let keepAwakeKey = "keepAwake"
    private var keepAwakeEnabled: Bool { UserDefaults.standard.bool(forKey: Self.keepAwakeKey) }

    init(startExpanded: Bool = false, demo: Bool = false, empty: Bool = false, samplePeeks: Bool = false,
         timerMinutes: Double? = nil) {
        let git = git
        isDemo = demo
        store = SessionStore(
            sources: empty ? [] : demo ? [.init(DemoProvider(), collapsed: 30, expanded: 30)] : [
                .init(ClaudeCodeProvider(), collapsed: 5, expanded: 2),
                .init(CodexProvider(), collapsed: 5, expanded: 2),
                .init(ProcessProvider(), collapsed: 5, expanded: 2),
                .init(OrcaProvider(), collapsed: 30, expanded: 5),
            ],
            gitInfo: { await git.info(for: $0, maxAge: $1) })

        let view = IslandView(
            model: model, store: store, metrics: metrics,
            onBandClick: { [weak self] in self?.update { $0.click() } },
            onSelect: { [weak self] session in self?.select(session) },
            onOpenPort: { [weak self] port in self?.open(port: port) })
        let hosting = IslandHostingView(rootView: view)
        hosting.sizingOptions = []
        hosting.onPointer = { [weak self] point in self?.pointerMoved(to: point) }
        hosting.interceptClick = { [weak self] point in self?.clickedOutsideCard(at: point) ?? false }
        let menu = NSMenu()
        let alertsAction = MenuAction { item in
            let enabled = item.state != .on
            UserDefaults.standard.set(enabled, forKey: Self.alertsKey)
            item.state = enabled ? .on : .off
        }
        self.alertsAction = alertsAction
        let alerts = menu.addItem(withTitle: "Show Alerts", action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
        alerts.target = alertsAction
        alerts.state = alertsEnabled ? .on : .off
        let keepAwakeAction = MenuAction { [weak self] item in
            let enabled = item.state != .on
            UserDefaults.standard.set(enabled, forKey: Self.keepAwakeKey)
            item.state = enabled ? .on : .off
            MainActor.assumeIsolated { self?.keepAwakeSwitched() }
        }
        self.keepAwakeAction = keepAwakeAction
        let awake = menu.addItem(withTitle: "Keep Awake While Agents Work",
                                 action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
        awake.target = keepAwakeAction
        awake.state = keepAwakeEnabled ? .on : .off

        // One countdown at a time. Starting another replaces it.
        let timerMenu = NSMenu()
        timerMenu.autoenablesItems = false
        for minutes in [15, 25, 45] {
            let action = MenuAction { [weak self] _ in
                MainActor.assumeIsolated { self?.startTimer(minutes: Double(minutes)) }
            }
            timerActions.append(action)
            timerMenu.addItem(withTitle: "\(minutes) Minutes", action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
                .target = action
        }
        timerMenu.addItem(.separator())
        let cancelAction = MenuAction { [weak self] _ in MainActor.assumeIsolated { self?.cancelTimer() } }
        timerActions.append(cancelAction)
        let cancel = timerMenu.addItem(withTitle: "Cancel Timer", action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
        cancel.target = cancelAction
        cancel.isEnabled = false
        cancelTimerItem = cancel
        menu.addItem(withTitle: "Timer", action: nil, keyEquivalent: "").submenu = timerMenu
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Tiny Crew", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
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

        power.onChange = { [weak self] reading in self?.powerChanged(to: reading) }
        power.start()
        strain.onChange = { [weak self] reading in self?.strainChanged(to: reading) }
        strain.start()

        observeSessions()
        place()
        if startExpanded { update { $0.click() } }
        if samplePeeks { showSamplePeeks() }
        if let timerMinutes { startTimer(minutes: timerMinutes) }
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
    /// display, or the display asleep) the app does nothing until it is needed again, with
    /// one exception: while Keep Awake is on, the sessions are still watched, because
    /// with the display off that is the only way to know when to let the Mac sleep.
    private func setRunning(_ running: Bool) {
        guard running != isRunning else { return }
        isRunning = running
        if running {
            // Whatever changed while the island was out of sight is not news any more.
            watch.reset()
            lastPower = PowerSource.read()
            model.strain = StrainSource.read()
            store.start(expanded: trigger.isExpanded)
            metrics.start(expanded: trigger.isExpanded)
        } else {
            if !keepAwakeEnabled { store.stop() }
            metrics.stop()
        }
    }

    private var cardRect: CGRect {
        IslandLayout.expanded(notch: model.notch, sessionCount: store.sessions.count,
                              footer: model.footerHeight)
    }

    /// Sizes the panel for what it currently has to show. The frame changes in one step,
    /// never per animation frame: the island is drawn relative to `panelMinX`, so it stays
    /// where it is while the panel around it grows or shrinks.
    private func updatePanelFrame() {
        guard let notch else { return }
        let rect = panelIsLarge
            ? IslandLayout.panel(forCard: cardRect)
            : IslandLayout.collapsed(notch: model.notch, rightEar: panelEar)
        model.panelMinX = rect.minX
        panel.setFrame(IslandLayout.screenFrame(rect, notch: notch), display: false)
    }

    // MARK: Sessions

    /// Reacts to the sessions changing: a state change may be worth a peek, the right ear
    /// comes and goes with the sessions, and an open card changes height.
    private func observeSessions() {
        withObservationTracking {
            _ = store.sessions
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.sessionsChanged()
                self?.observeSessions()
            }
        }
    }

    private func sessionsChanged() {
        for peek in watch.peeks(for: store.sessions, now: Date()) { offer(peek) }
        syncEar()
        updatePanelFrame()
        syncKeepAwake()
    }

    // MARK: Timer

    private func startTimer(minutes: Double) {
        timerWork?.cancel()
        let countdown = Countdown(minutes: minutes, from: Date())
        model.countdown = countdown
        cancelTimerItem?.isEnabled = true
        let work = DispatchWorkItem { [weak self] in self?.timerFinished() }
        timerWork = work
        // On the wall clock, so time asleep counts and a timer that ran out then ends on wake.
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + countdown.length, execute: work)
        syncEar()
    }

    private func cancelTimer() {
        timerWork?.cancel()
        timerWork = nil
        model.countdown = nil
        cancelTimerItem?.isEnabled = false
        syncEar()
    }

    private func timerFinished() {
        cancelTimer()
        // The one sound Tiny Crew makes: a timer that can be missed is not a timer.
        NSSound(named: "Glass")?.play()
        offer(.timerDone)
    }

    // MARK: Keep awake

    private func keepAwakeSwitched() {
        // Out of sight, the sessions are watched only for this.
        if !isRunning {
            if keepAwakeEnabled { store.start(expanded: false) } else { store.stop() }
        }
        syncKeepAwake()
    }

    /// Takes or releases the hold on idle sleep. Only idle system sleep is blocked: the
    /// display still turns off, and closing the lid still sleeps the Mac. macOS drops the
    /// hold by itself if Tiny Crew quits.
    private func syncKeepAwake() {
        let working = store.sessions.contains { $0.state == .working }
        let hold = keepAwake.update(enabled: keepAwakeEnabled, working: working, power: lastPower, at: now)
        if hold, awakeToken == nil {
            awakeToken = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled,
                                                               reason: "An AI agent is working")
        } else if !hold, let token = awakeToken {
            ProcessInfo.processInfo.endActivity(token)
            awakeToken = nil
        }
        if model.holdingAwake != hold { model.holdingAwake = hold }

        awakeWork?.cancel()
        awakeWork = nil
        if let deadline = keepAwake.deadline {
            let work = DispatchWorkItem { [weak self] in self?.syncKeepAwake() }
            awakeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, deadline - now), execute: work)
        }
    }

    // MARK: Peeks

    private func powerChanged(to reading: PowerReading) {
        let peek = PowerRule.peek(from: lastPower, to: reading)
        lastPower = reading
        if let peek { offer(peek) }
        syncKeepAwake()
    }

    private func strainChanged(to reading: SystemStrain) {
        let peek = StrainRule.peek(from: model.strain, to: reading)
        if model.strain != reading { model.strain = reading }
        if let peek { offer(peek) }
    }

    /// Shows a peek if the arbiter lets it through, and sets the timer that takes it down.
    private func offer(_ peek: Peek) {
        guard isRunning else { return }
        let before = arbiter
        arbiter.offer(peek, at: now, inputWaiting: SessionPresentation.rollup(store.sessions) == .needsInput,
                      enabled: alertsEnabled, cardOpen: trigger.isExpanded)
        guard arbiter != before else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: peek.announcement,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
        schedulePeekEnd()
        syncEar()
    }

    private func schedulePeekEnd() {
        peekWork?.cancel()
        peekWork = nil
        guard let deadline = arbiter.deadline else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            arbiter.tick(at: now)
            if arbiter.current == nil { syncEar(shrinkingWith: peekLeaveAnimation) } else { schedulePeekEnd() }
        }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, deadline - now), execute: work)
    }

    /// Width the right ear should have now: a peek's, the usual one, or none.
    private var wantedEar: CGFloat {
        guard let peek = arbiter.current else {
            if !store.sessions.isEmpty { return IslandLayout.rightEar }
            return model.countdown == nil ? 0 : IslandLayout.timerEar
        }
        var content = PeekLabel.width(of: peek)
        if IslandView.peekIsAppended(peek, to: store.sessions) {
            let count = SessionPresentation.countLabel(store.sessions.count) as NSString
            let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
            content += 8 + 5 + ceil(count.size(withAttributes: [.font: font]).width) + IslandView.peekGap
        }
        return IslandLayout.peekEar(contentWidth: content)
    }

    /// Slides the right ear to the width it should have. The panel is made wide enough
    /// before the ear grows and narrowed after it has shrunk, in one step each time: the
    /// frame never changes per animation frame, and outside a slide it equals the pill.
    private func syncEar(shrinkingWith shrink: Animation? = nil) {
        let target = wantedEar
        let peek = arbiter.current
        guard target != model.rightEar || peek != model.peek || target != panelEar else { return }
        if target >= panelEar {
            panelEar = target
            updatePanelFrame()
            DispatchQueue.main.async { [self] in
                // Something newer may have been asked for in the meantime; it made its own call.
                guard wantedEar == target, arbiter.current == peek else { return }
                withAnimation(earAnimation) {
                    model.rightEar = target
                    model.peek = peek
                }
            }
        } else {
            withAnimation(shrink ?? earAnimation, completionCriteria: .logicallyComplete) {
                model.rightEar = target
                model.peek = peek
            } completion: { [self] in
                guard model.rightEar == target, wantedEar == target else { return }
                panelEar = target
                updatePanelFrame()
            }
        }
    }

    /// `--peeks`: every kind of peek once, four seconds apart, for looking at them.
    private func showSamplePeeks() {
        let samples = [
            Peek(kind: .chargerConnected, text: "78%"), Peek(kind: .chargerRemoved, text: "78%"),
            Peek(kind: .lowBattery, text: "Low 20%"), Peek(kind: .done, text: "atlas-web"),
            Peek(kind: .needsInput, text: "atlas-api"), Peek(kind: .lowBattery, text: "Low 10%", isCritical: true),
            Peek(kind: .done, text: "a-repository-with-a-very-long-name"),
            Peek(kind: .hot, text: "Running hot"), Peek(kind: .memoryLow, text: "Memory low"), .timerDone,
        ]
        for (index, peek) in samples.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3 + 4 * Double(index)) { [weak self] in
                print("peek: \(peek.announcement)")
                self?.offer(peek)
            }
        }
    }

    private func open(port: Int) {
        update { $0.dismiss() }
        if let url = URL(string: "http://localhost:\(port)") { NSWorkspace.shared.open(url) }
    }

    /// Looks for listening ports now and every 5 s until the card closes. Nothing is
    /// scanned while collapsed: the strip can only be seen in the open card.
    private func watchPorts() {
        portsTask?.cancel()
        if isDemo {
            model.ports = [3000, 5173]
            return
        }
        portsTask = Task { [weak self] in
            while !Task.isCancelled {
                // Every process's descriptors are read, so this stays off the main thread.
                let ports = await Task.detached(priority: .utility) { DevServers.ports(from: DevServers.scan()) }.value
                guard let self, !Task.isCancelled else { return }
                if ports != model.ports {
                    model.ports = ports
                    updatePanelFrame()
                }
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            }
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
    /// Critically damped, so the ear does not bounce into the notch on its way back.
    private var peekLeaveAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.24, dampingFraction: 1.0)
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func pointerMoved(to point: CGPoint?) {
        model.pointer = point
        // What counts as "inside" is the pill when closed, and the card plus a margin when open.
        let target = trigger.isExpanded
            ? cardRect.insetBy(dx: -IslandLayout.hoverMargin, dy: -IslandLayout.hoverMargin)
            : IslandLayout.collapsed(notch: model.notch, rightEar: model.rightEar)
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
        // The card says everything a peek would.
        arbiter.clear()
        schedulePeekEnd()
        syncEar()
        panelIsLarge = true
        updatePanelFrame()
        // Rows hold their places while the card is open, so one cannot move from under a click.
        store.freezeOrder = true
        metrics.start(expanded: true)
        watchPorts()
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
        portsTask?.cancel()
        portsTask = nil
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

/// Lets a menu item call a closure.
private final class MenuAction: NSObject {
    private let run: (NSMenuItem) -> Void

    init(_ run: @escaping (NSMenuItem) -> Void) {
        self.run = run
    }

    @objc func fire(_ sender: NSMenuItem) {
        run(sender)
    }
}
