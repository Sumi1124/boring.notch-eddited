// Usage: swift make_icon.swift <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(red: 0.10, green: 0.47, blue: 0.95, alpha: 1),
               ending: NSColor(red: 0.20, green: 0.66, blue: 1, alpha: 1))!.draw(in: tile, angle: 90)
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: 232, y: 232, width: 560, height: 560)).fill()

    let hands = NSBezierPath()
    hands.move(to: NSPoint(x: 512, y: 700))
    hands.line(to: NSPoint(x: 512, y: 512))
    hands.line(to: NSPoint(x: 640, y: 440))
    hands.lineWidth = 52
    hands.lineCapStyle = .round
    hands.lineJoinStyle = .round
    NSColor(red: 0.07, green: 0.16, blue: 0.32, alpha: 1).setStroke()
    hands.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
