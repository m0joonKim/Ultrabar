// Draws Ultrabar's app icon and writes Resources/AppIcon.icns.
//
//   swift scripts/make-icon.swift
//
// The icon is drawn here rather than kept only as an image, so that it can be
// changed and redrawn at every size. It follows the macOS icon grid: a rounded
// square of 824 points in a 1024-point canvas.
import AppKit

let canvas: CGFloat = 1024

func draw(in context: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // The tile's shadow, as other macOS icons have.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    context.addPath(shape)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    // Indigo to deep blue, lighter at the top.
    context.saveGState()
    context.addPath(shape)
    context.clip()
    let colors = [
        NSColor(srgbRed: 0.42, green: 0.45, blue: 1.00, alpha: 1).cgColor,
        NSColor(srgbRed: 0.20, green: 0.18, blue: 0.62, alpha: 1).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.minY), options: [])
    context.restoreGState()

    // The headphones, in white with a soft shadow.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: NSColor.black.withAlphaComponent(0.25).cgColor)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.setFillColor(NSColor.white.cgColor)
    context.setStrokeColor(NSColor.white.cgColor)

    // The headband: half a circle, running down into the ear cups.
    let center = CGPoint(x: 512, y: 500)
    let radius: CGFloat = 250
    context.setLineWidth(54)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: center.x - radius, y: 420))
    context.addLine(to: CGPoint(x: center.x - radius, y: center.y))
    context.addArc(center: center, radius: radius, startAngle: .pi, endAngle: 0, clockwise: true)
    context.addLine(to: CGPoint(x: center.x + radius, y: 420))
    context.strokePath()

    // The ear cups.
    for x in [center.x - radius, center.x + radius] {
        let cup = CGRect(x: x - 72, y: 250, width: 144, height: 250)
        context.addPath(CGPath(roundedRect: cup, cornerWidth: 64, cornerHeight: 64, transform: nil))
        context.fillPath()
    }
    context.endTransparencyLayer()
    context.restoreGState()
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    let context = graphics.cgContext
    context.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)
    draw(in: context)
    graphics.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(size: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try png(size: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
if CommandLine.arguments.count > 1 {
    // A preview at full size, for looking at the icon.
    try png(size: 1024).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
print(iconutil.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
