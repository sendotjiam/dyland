// Draws the app icon. After a change, from the repository's root:
//   swift scripts/icon.swift /tmp/AppIcon.iconset
//   iconutil -c icns /tmp/AppIcon.iconset -o scripts/AppIcon.icns
// The runner in its headband, standing under the notch.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// The icon at `pixels` square, drawn on a 1024 grid with the origin at the bottom left.
func icon(pixels: Int) -> CGImage {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    c.scaleBy(x: scale, y: scale)
    c.setLineCap(.round)
    c.setLineJoin(.round)

    func fill(_ path: CGPath, _ fillColor: CGColor) {
        c.setFillColor(fillColor)
        c.addPath(path)
        c.fillPath()
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry), transform: nil)
    }

    // Apple's grid: an 824 square inside 1024, with a soft shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000000, 0.35))
    fill(tile, color(0x6E3A78))
    c.restoreGState()
    c.addPath(tile)
    c.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [color(0x2B3570), color(0x7A3F86), color(0xE8785C)] as CFArray,
                              locations: [0, 0.5, 1])!
    c.drawLinearGradient(gradient, start: CGPoint(x: 180, y: 924), end: CGPoint(x: 844, y: 100), options: [])

    // The creature: feet, body, headband, face.
    let cream = color(0xFFF1DC), red = color(0xE5484D), ink = color(0x1C1C1E)
    fill(oval(424, 204, 66, 50), cream)
    fill(oval(620, 204, 66, 50), cream)

    // The headband's loose ends, behind the body.
    c.setStrokeColor(red)
    c.setLineWidth(58)
    for end in [CGPoint(x: 176, y: 658), CGPoint(x: 190, y: 508)] {
        c.move(to: CGPoint(x: 318, y: 584))
        c.addLine(to: end)
        c.strokePath()
    }

    let body = CGPath(roundedRect: CGRect(x: 262, y: 196, width: 520, height: 548),
                      cornerWidth: 256, cornerHeight: 256, transform: nil)
    fill(body, cream)
    c.saveGState()
    c.addPath(body)
    c.clip()
    c.setFillColor(red)
    c.fill(CGRect(x: 240, y: 536, width: 564, height: 96))
    c.restoreGState()

    for x in [442, 634] as [CGFloat] {
        fill(oval(x, 434, 42, 48), ink)
        fill(oval(x + 14, 452, 14, 14), color(0xFFFFFF))
    }
    c.setStrokeColor(ink)
    c.setLineWidth(24)
    c.move(to: CGPoint(x: 494, y: 350))
    c.addQuadCurve(to: CGPoint(x: 582, y: 350), control: CGPoint(x: 538, y: 300))
    c.strokePath()

    // The notch, along the top edge.
    fill(CGPath(roundedRect: CGRect(x: 292, y: 826, width: 440, height: 300),
                cornerWidth: 46, cornerHeight: 46, transform: nil), color(0x000000))
    return c.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for (scale, suffix) in [(1, ""), (2, "@2x")] {
        let png = NSBitmapImageRep(cgImage: icon(pixels: size * scale)).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
