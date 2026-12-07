// Draws Brio's app icon: a glowing sun breaking out of a dark screen tile.
import AppKit

let output = CommandLine.arguments[1]
let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGradient(colors: [
        NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.20, alpha: 1),
        NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.36, alpha: 1),
    ])!.draw(in: tilePath, angle: 90)

    NSGraphicsContext.saveGraphicsState()
    tilePath.addClip()
    let center = NSPoint(x: 512, y: 512)
    // Glow
    NSGradient(colors: [
        NSColor(calibratedRed: 1, green: 0.85, blue: 0.40, alpha: 0.95),
        NSColor(calibratedRed: 1, green: 0.55, blue: 0.15, alpha: 0.35),
        NSColor(calibratedRed: 1, green: 0.45, blue: 0.10, alpha: 0),
    ])!.draw(fromCenter: center, radius: 0, toCenter: center, radius: 470, options: [])
    // Rays
    let rays = NSBezierPath()
    for i in 0..<12 {
        let a = Double(i) / 12 * 2 * .pi
        let inner = 235.0, outer = i % 2 == 0 ? 360.0 : 320.0
        rays.move(to: NSPoint(x: center.x + cos(a) * inner, y: center.y + sin(a) * inner))
        rays.line(to: NSPoint(x: center.x + cos(a) * outer, y: center.y + sin(a) * outer))
    }
    rays.lineWidth = 44
    rays.lineCapStyle = .round
    NSColor(calibratedRed: 1, green: 0.93, blue: 0.70, alpha: 1).setStroke()
    rays.stroke()
    // Disc
    let disc = NSBezierPath(ovalIn: NSRect(x: center.x - 180, y: center.y - 180, width: 360, height: 360))
    NSGradient(colors: [
        NSColor(calibratedRed: 1, green: 0.98, blue: 0.88, alpha: 1),
        NSColor(calibratedRed: 1, green: 0.78, blue: 0.30, alpha: 1),
    ])!.draw(in: disc, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    return true
}
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
