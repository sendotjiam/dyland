import CoreGraphics
import Foundation

/// The runner: a round creature like the crew's, in a headband, drawn in code as six poses
/// of one stride. No agent wears a headband: the runner stands for the Mac, not a session.
///
/// It faces right in an 18 x 14 pt box. The poses are opaque white on clear, to be used as
/// a mask, so the eyes and the headband are holes.
public enum StriderPoses {
    public static let size = CGSize(width: 18, height: 14)
    public static let frameCount = 6

    /// One pose as an image, `scale` pixels per point.
    public static func image(frame: Int, scale: CGFloat = 2) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(gray: 1, alpha: 1)
        context.setStrokeColor(gray: 1, alpha: 1)
        context.setLineCap(.round)

        // Half a frame in, so the legs are never drawn exactly on top of each other.
        let phase = (Double(frame % frameCount) + 0.5) / Double(frameCount) * 2 * .pi
        // The body is highest while the legs are furthest apart.
        let bob = 0.7 * abs(sin(phase))
        let body = CGRect(x: 5.6, y: 5 + bob, width: 8.6, height: 7.5)

        // Two legs, half a stride apart. A leg lifts while it swings forward.
        context.setLineWidth(1.9)
        for angle in [phase, phase + .pi] {
            context.move(to: CGPoint(x: body.midX + 0.9 * sin(angle), y: body.minY + 1))
            context.addLine(to: CGPoint(x: body.midX + 4 * sin(angle), y: 1.5 + 2 * max(0, cos(angle))))
            context.strokePath()
        }

        context.addPath(CGPath(roundedRect: body, cornerWidth: 3.75, cornerHeight: 3.75, transform: nil))
        context.fillPath()
        // The front arm, swinging against the front leg.
        let arm = CGPoint(x: body.maxX - 0.3 - 0.8 * sin(phase), y: body.minY + 1.7)
        context.fillEllipse(in: CGRect(x: arm.x - 1.1, y: arm.y - 1.1, width: 2.2, height: 2.2))

        // The headband's two loose ends flick twice a stride, so speed shows at a glance.
        let knot = CGPoint(x: body.minX + 0.9, y: body.maxY - 2)
        context.setLineWidth(1.2)
        for rise in [0.7, -1.3] {
            context.move(to: knot)
            context.addLine(to: CGPoint(x: 1.6, y: knot.y + rise + 0.7 * sin(2 * phase)))
            context.strokePath()
        }

        // Solid white is left above the headband and between it and the eyes, or at this
        // size the three run together and look like dark glasses.
        context.setBlendMode(.clear)
        context.fill(CGRect(x: body.minX, y: body.maxY - 2.5, width: body.width, height: 0.8))
        for x in [body.midX + 0.8, body.midX + 3] {
            context.fillEllipse(in: CGRect(x: x - 0.75, y: body.maxY - 5.4, width: 1.5, height: 1.7))
        }
        return context.makeImage()
    }
}
