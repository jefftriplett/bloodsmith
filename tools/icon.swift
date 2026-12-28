// Draws the app icon: a drop of blood cut into window panes.
// Run through `just icon`, which writes app/AppIcon.icns.
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])

func color(_ rgb: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
}

func gradient(_ top: Int, _ bottom: Int) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(top), color(bottom)] as CFArray, locations: [0, 1])!
}

/// Laid out on a 1024 point canvas, the size Apple's icon grid uses.
func draw(_ c: CGContext, pixels: Int) {
    let scale = CGFloat(pixels) / 1024
    c.scaleBy(x: scale, y: scale)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    c.saveGState()
    c.addPath(CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil))
    c.clip()
    c.drawLinearGradient(gradient(0x3A1216, 0x140809), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    c.restoreGState()

    let drop = CGMutablePath(), middle = CGPoint(x: 512, y: 422), radius: CGFloat = 214
    drop.move(to: CGPoint(x: 512, y: 838))
    drop.addCurve(to: CGPoint(x: middle.x + radius, y: middle.y), control1: CGPoint(x: 566, y: 716), control2: CGPoint(x: middle.x + radius, y: 566))
    drop.addArc(center: middle, radius: radius, startAngle: 0, endAngle: .pi, clockwise: true)
    drop.addCurve(to: CGPoint(x: 512, y: 838), control1: CGPoint(x: middle.x - radius, y: 566), control2: CGPoint(x: 458, y: 716))
    drop.closeSubpath()

    // Three windows: one tall on the left, two stacked on the right. Small
    // sizes get a wider gap so it does not blur away.
    let gap: CGFloat = pixels <= 32 ? 64 : 30
    let left = CGRect(x: 200, y: 150, width: 312 - gap / 2, height: 720)
    let upper = CGRect(x: 512 + gap / 2, y: 440 + gap / 2, width: 312, height: 430)
    let lower = CGRect(x: 512 + gap / 2, y: 150, width: 312, height: 290 - gap / 2)
    for (pane, shades) in [(left, (0xFF5A5C, 0xC81E28)), (upper, (0xE5383B, 0xB01620)), (lower, (0xA3151F, 0x7A0C16))] {
        c.saveGState()
        c.addPath(drop)
        c.clip()
        c.clip(to: pane)
        c.drawLinearGradient(gradient(shades.0, shades.1), start: CGPoint(x: 512, y: min(pane.maxY, 838)), end: CGPoint(x: 512, y: max(pane.minY, 208)), options: [])
        c.restoreGState()
    }
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(c, pixels: pixels)
        let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
