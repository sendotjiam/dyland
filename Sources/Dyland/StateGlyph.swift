import AppKit
import DylandCore
import QuartzCore
import SwiftUI

/// The 8 x 8 mark for a session state. Each state has its own outline, so colour is never
/// the only cue: diamond (needs input), disc (working), bar (live), ring (idle).
///
/// It is a Core Animation layer and not a SwiftUI shape because two states pulse. A layer
/// animation runs in the window server; a repeating SwiftUI animation would redraw in this
/// process on every frame for as long as an agent is working.
struct StateGlyph: NSViewRepresentable {
    var state: SessionState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> GlyphView { GlyphView() }

    func updateNSView(_ view: GlyphView, context: Context) {
        view.pulses = !reduceMotion
        view.state = state
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: GlyphView, context: Context) -> CGSize? {
        CGSize(width: 8, height: 8)
    }
}

final class GlyphView: NSView {
    private let shape = CAShapeLayer()
    var pulses = true
    var state: SessionState = .idle {
        didSet { refresh() }
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        wantsLayer = true
        shape.frame = bounds
        layer?.addSublayer(shape)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Layer animations are dropped when a view leaves its window, so add them back.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }

    private func refresh() {
        let color = state.nsColor.cgColor
        shape.fillColor = color
        shape.strokeColor = nil
        shape.lineWidth = 0
        var pulse: (low: Float, period: CFTimeInterval)?
        switch state {
        case .needsInput:
            let diamond = CGMutablePath()
            diamond.addLines(between: [CGPoint(x: 4, y: 0.3), CGPoint(x: 7.7, y: 4),
                                       CGPoint(x: 4, y: 7.7), CGPoint(x: 0.3, y: 4)])
            diamond.closeSubpath()
            shape.path = diamond
            pulse = (0.55, 1.8)
        case .working:
            shape.path = CGPath(ellipseIn: CGRect(x: 0.5, y: 0.5, width: 7, height: 7), transform: nil)
            pulse = (0.65, 1.4)
        case .live:
            shape.path = CGPath(roundedRect: CGRect(x: 0.5, y: 2.5, width: 7, height: 3),
                                cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
        case .idle:
            shape.path = CGPath(ellipseIn: CGRect(x: 1.25, y: 1.25, width: 5.5, height: 5.5), transform: nil)
            shape.fillColor = nil
            shape.strokeColor = color
            shape.lineWidth = 1.5
        }

        shape.removeAnimation(forKey: "pulse")
        if let pulse, pulses, window != nil {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 1
            animation.toValue = pulse.low
            animation.duration = pulse.period / 2
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            shape.add(animation, forKey: "pulse")
        }
    }
}
