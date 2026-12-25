import CoreGraphics
import Foundation

/// The runner: a small walking figure, drawn in code as six poses of one stride.
///
/// It is a head and three round-capped strokes (torso, arms, legs) in an 18 x 14 pt box,
/// facing right. The poses are opaque white on clear, to be used as a mask.
public enum StriderPoses {
    public static let size = CGSize(width: 18, height: 14)
    public static let frameCount = 6

    /// The points of one pose, in a box with the origin at the bottom left.
    struct Pose: Equatable {
        var head: CGPoint
        var torso: [CGPoint]
        var arms: [CGPoint]
        var legs: [CGPoint]
    }

    static func pose(frame: Int) -> Pose {
        let phase = Double(frame % frameCount) / Double(frameCount) * 2 * .pi
        let swing = 0.75 * sin(phase)            // thigh angle of the leading leg, radians from straight down
        let bob = 0.4 * cos(2 * phase)           // the body rises twice per stride
        let hip = CGPoint(x: 8.6, y: 6.3 + bob)
        let shoulder = CGPoint(x: 9.0, y: 9.8 + bob)

        func limb(from origin: CGPoint, angle: Double, length: Double) -> CGPoint {
            CGPoint(x: origin.x + length * sin(angle), y: origin.y - length * cos(angle))
        }
        /// Knee and foot of a leg whose thigh is at `angle`. The knee folds most while the leg swings forward.
        func leg(angle: Double, phase: Double) -> (knee: CGPoint, foot: CGPoint) {
            let knee = limb(from: hip, angle: angle, length: 2.6)
            let bend = 0.15 + 0.9 * max(0, cos(phase))
            return (knee, limb(from: knee, angle: angle - bend, length: 2.6))
        }
        let front = leg(angle: swing, phase: phase)
        let back = leg(angle: -swing, phase: phase + .pi)
        return Pose(
            head: CGPoint(x: 9.4, y: 12.0 + bob),
            torso: [shoulder, hip],
            // Arms swing against the legs.
            arms: [limb(from: shoulder, angle: -swing * 0.9, length: 3.0), shoulder,
                   limb(from: shoulder, angle: swing * 0.9, length: 3.0)],
            legs: [back.foot, back.knee, hip, front.knee, front.foot])
    }

    /// One pose as an image, `scale` pixels per point.
    public static func image(frame: Int, scale: CGFloat = 2) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let pose = pose(frame: frame)
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(gray: 1, alpha: 1)
        context.setStrokeColor(gray: 1, alpha: 1)
        context.setLineWidth(1.5)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.fillEllipse(in: CGRect(x: pose.head.x - 1.4, y: pose.head.y - 1.4, width: 2.8, height: 2.8))
        for stroke in [pose.torso, pose.arms, pose.legs] {
            context.addLines(between: stroke)
            context.strokePath()
        }
        return context.makeImage()
    }
}
