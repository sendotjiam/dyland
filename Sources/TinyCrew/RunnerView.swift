import AppKit
import TinyCrewCore
import QuartzCore
import SwiftUI

/// The runner beside the notch. It runs faster and leans further as CPU load rises,
/// and turns amber when the load stays high.
///
/// The six poses are rendered once and played by a Core Animation keyframe animation,
/// which the window server runs. This process only sets a speed when a new sample arrives.
struct RunnerView: NSViewRepresentable {
    var cadence: RunnerCadence

    func makeNSView(context: Context) -> RunnerLayerView { RunnerLayerView() }

    func updateNSView(_ view: RunnerLayerView, context: Context) {
        view.apply(cadence)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RunnerLayerView, context: Context) -> CGSize? {
        StriderPoses.size
    }
}

final class RunnerLayerView: NSView {
    /// Frame rate the animation is authored at; the layer's speed scales it from there.
    private static let baseRate = 4.0
    private static let white = NSColor(white: 1, alpha: 0.92).cgColor
    private static let amber = NSColor(srgbRed: 1.0, green: 0.702, blue: 0.251, alpha: 1).cgColor

    /// A block of colour, cut to the runner's shape by `poses`.
    private let figure = CALayer()
    private let poses = CALayer()
    private var cadence = RunnerCadence()

    init() {
        super.init(frame: NSRect(origin: .zero, size: StriderPoses.size))
        wantsLayer = true
        figure.bounds = bounds
        // Lean about the feet, not the middle.
        figure.anchorPoint = CGPoint(x: 0.5, y: 0)
        figure.position = CGPoint(x: bounds.midX, y: 0)
        figure.backgroundColor = Self.white
        poses.frame = bounds
        figure.mask = poses
        layer?.addSublayer(figure)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Layer animations are dropped when a view leaves its window, so start again on return.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        let scale = window?.backingScaleFactor ?? 2
        poses.contentsScale = scale
        let frames = (0..<StriderPoses.frameCount).compactMap { StriderPoses.image(frame: $0, scale: scale) }
        poses.contents = frames.first
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames
        animation.calculationMode = .discrete
        animation.duration = Double(frames.count) / Self.baseRate
        animation.repeatCount = .infinity
        poses.add(animation, forKey: "run")
        apply(cadence)
    }

    func apply(_ cadence: RunnerCadence) {
        self.cadence = cadence
        // Changing a layer's speed moves its clock, which would make the runner skip.
        // Re-basing the clock at the current moment keeps the stride continuous.
        let parentNow = poses.superlayer?.convertTime(CACurrentMediaTime(), from: nil) ?? CACurrentMediaTime()
        let localNow = poses.convertTime(CACurrentMediaTime(), from: nil)
        poses.timeOffset = localNow
        poses.beginTime = parentNow
        poses.speed = Float(cadence.framesPerSecond / Self.baseRate)

        // The runner faces right, so leaning forward is a clockwise turn.
        figure.transform = CATransform3DMakeRotation(-cadence.leanDegrees * .pi / 180, 0, 0, 1)
        figure.backgroundColor = cadence.isHot ? Self.amber : Self.white
    }
}
