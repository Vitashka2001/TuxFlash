// Renders the app icon into TuxFlash/Assets.xcassets/AppIcon.appiconset.
// Usage: swift scripts/make-icon.swift   (run from the repository root)
import AppKit

let canvas: CGFloat = 1024

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func drawIcon() {
    // Background tile on the macOS icon grid (824 pt, ~185 pt corners).
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGradient(starting: color(0x1D3FBF), ending: color(0x12A7A0))!.draw(in: tilePath, angle: -60)

    // Soft shadow under the stick.
    let shadow = NSShadow()
    shadow.shadowColor = color(0x000000, 0.30)
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.shadowBlurRadius = 30
    NSGraphicsContext.saveGraphicsState()
    shadow.set()

    // Metal connector (top) with two contact windows.
    let connector = NSRect(x: 422, y: 640, width: 180, height: 170)
    color(0xE6EAF0).setFill()
    NSBezierPath(roundedRect: connector, xRadius: 18, yRadius: 18).fill()

    // Stick body.
    let body = NSRect(x: 362, y: 210, width: 300, height: 460)
    color(0xFFFFFF).setFill()
    NSBezierPath(roundedRect: body, xRadius: 56, yRadius: 56).fill()
    NSGraphicsContext.restoreGraphicsState()

    color(0x1D3FBF, 0.85).setFill()
    NSBezierPath(roundedRect: NSRect(x: 462, y: 730, width: 36, height: 36), xRadius: 6, yRadius: 6).fill()
    NSBezierPath(roundedRect: NSRect(x: 526, y: 730, width: 36, height: 36), xRadius: 6, yRadius: 6).fill()

    // Lightning bolt on the body.
    let bolt = NSBezierPath()
    bolt.move(to: NSPoint(x: 548, y: 610))
    bolt.line(to: NSPoint(x: 432, y: 430))
    bolt.line(to: NSPoint(x: 508, y: 430))
    bolt.line(to: NSPoint(x: 472, y: 270))
    bolt.line(to: NSPoint(x: 598, y: 470))
    bolt.line(to: NSPoint(x: 520, y: 470))
    bolt.close()
    NSGradient(starting: color(0xFFC83D), ending: color(0xFF8A1F))!.draw(in: bolt, angle: -90)
}

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: canvas, height: canvas)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: "TuxFlash/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(pixels: points * scale).write(to: set.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: set.appendingPathComponent("Contents.json"))
try #"{"info":{"author":"xcode","version":1}}"#.data(using: .utf8)!
    .write(to: set.deletingLastPathComponent().appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icons to \(set.relativePath)")
