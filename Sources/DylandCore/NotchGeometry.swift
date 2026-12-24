import CoreGraphics
import Foundation

/// Where the notch and the island sit on a screen, in screen coordinates (origin bottom left).
public enum NotchGeometry {
    /// The notch, from what `NSScreen` reports: the height of the top safe area and the
    /// widths of the usable strips on either side of it. Nil when the screen has no notch.
    public static func notchRect(screenFrame: CGRect, safeAreaTop: CGFloat,
                                 leftAreaWidth: CGFloat, rightAreaWidth: CGFloat) -> CGRect? {
        let width = screenFrame.width - leftAreaWidth - rightAreaWidth
        guard safeAreaTop > 0, width > 0 else { return nil }
        return CGRect(x: screenFrame.minX + leftAreaWidth, y: screenFrame.maxY - safeAreaTop,
                      width: width, height: safeAreaTop)
    }

    /// The collapsed island: the notch plus an ear of the given width on each side.
    public static func pillFrame(notch: CGRect, leftEar: CGFloat, rightEar: CGFloat) -> CGRect {
        CGRect(x: notch.minX - leftEar, y: notch.minY,
               width: leftEar + notch.width + rightEar, height: notch.height)
    }
}
