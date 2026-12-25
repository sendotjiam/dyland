import AppKit
import QuartzCore
import SwiftUI
import TinyCrewCore

/// The creature at the start of a session's row.
///
/// Like the runner, its frames are drawn once and stepped by Core Animation in the window
/// server. It exists only while the card is open. With Reduce Motion on it holds one pose.
struct CrewView: NSViewRepresentable {
    var agent: AgentKind
    var state: SessionState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> CrewLayerView { CrewLayerView() }

    func updateNSView(_ view: CrewLayerView, context: Context) {
        view.show(.init(agent: agent, state: state, moves: !reduceMotion))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: CrewLayerView, context: Context) -> CGSize? {
        CrewPoses.size
    }
}

final class CrewLayerView: NSView {
    struct Look: Equatable {
        var agent: AgentKind
        var state: SessionState
        var moves: Bool
    }

    private let figure = CALayer()
    private var look: Look?

    init() {
        super.init(frame: NSRect(origin: .zero, size: CrewPoses.size))
        wantsLayer = true
        figure.frame = bounds
        layer?.addSublayer(figure)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Rows are redrawn on every pointer move, so only a real change restarts the loop.
    func show(_ look: Look) {
        guard look != self.look else { return }
        self.look = look
        refresh()
    }

    /// Layer animations are dropped when a view leaves its window, so start again on return.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }

    private func refresh() {
        guard let look, let window else { return }
        let scale = window.backingScaleFactor
        let frames = (0..<CrewPoses.frameCount(look.state)).compactMap {
            CrewPoses.image(agent: look.agent, state: look.state, frame: $0, scale: scale)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        figure.contentsScale = scale
        figure.contents = frames.first
        CATransaction.commit()
        figure.removeAnimation(forKey: "loop")
        guard look.moves, frames.count > 1 else { return }
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames
        animation.calculationMode = .discrete
        animation.duration = Double(frames.count) / CrewPoses.framesPerSecond(look.state)
        animation.repeatCount = .infinity
        figure.add(animation, forKey: "loop")
    }
}
