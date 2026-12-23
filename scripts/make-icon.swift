// Draws the app icon (a clock face on a sunset tile) into an .iconset folder.
// Usage: swift scripts/make-icon.swift dist/AppIcon.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let tile = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let path = NSBezierPath(roundedRect: tile, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(colors: [NSColor(srgbRed: 0.12, green: 0.20, blue: 0.38, alpha: 1),
                        NSColor(srgbRed: 0.95, green: 0.55, blue: 0.45, alpha: 1)])?.draw(in: path, angle: -60)
    // Clock face
    let face = NSRect(x: s * 0.27, y: s * 0.27, width: s * 0.46, height: s * 0.46)
    NSColor.white.withAlphaComponent(0.95).setFill()
    NSBezierPath(ovalIn: face).fill()
    // Progress arc
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: s / 2, y: s / 2), radius: s * 0.27, startAngle: 90, endAngle: -160, clockwise: true)
    arc.lineWidth = s * 0.045
    arc.lineCapStyle = .round
    NSColor(srgbRed: 1.0, green: 0.85, blue: 0.35, alpha: 1).setStroke()
    arc.stroke()
    // Hands
    let hands = NSBezierPath()
    hands.move(to: NSPoint(x: s / 2, y: s / 2))
    hands.line(to: NSPoint(x: s / 2, y: s * 0.66))
    hands.move(to: NSPoint(x: s / 2, y: s / 2))
    hands.line(to: NSPoint(x: s * 0.61, y: s * 0.45))
    hands.lineWidth = s * 0.035
    hands.lineCapStyle = .round
    NSColor(srgbRed: 0.12, green: 0.20, blue: 0.38, alpha: 1).setStroke()
    hands.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        if let data = draw(size * scale) { try data.write(to: out.appendingPathComponent(name)) }
    }
}
print("Icon images written to \(out.path)")
