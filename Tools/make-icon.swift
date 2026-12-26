import AppKit
import CoreGraphics

// App icon: a calm blue (the Pomodoro's colour in the app) with a gentle light-to-deep fall, and ONE white
// hand-drawn symbol — the tomato clock of the web app's icon: a tomato with two leaves and a clock's hands.
// 24-point grid, one 1.9 stroke with round ends, no fill, opaque on iPhone (TestFlight refuses transparency).
// Hand-drawn, because Apple's licence does not allow SF Symbols in app icons.   Run from the repo:  swift Tools/make-icon.swift
let top = CGColor(red: 0x3B / 255.0, green: 0x7B / 255.0, blue: 0xF0 / 255.0, alpha: 1)
let bottom = CGColor(red: 0x1E / 255.0, green: 0x55 / 255.0, blue: 0xD0 / 255.0, alpha: 1)
func symbol(_ ctx: CGContext) {
    // Taken over from the web app's own hand-drawn icon: a tomato, wobbly on purpose, two leaves and a stem,
    // and a clock's two hands inside.
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 12.12, y: 6.57))
    body.addCurve(to: CGPoint(x: 3.07, y: 13.52), control1: CGPoint(x: 7.54, y: 6.08), control2: CGPoint(x: 3.32, y: 9.18))
    body.addCurve(to: CGPoint(x: 12.12, y: 21.58), control1: CGPoint(x: 2.82, y: 18.1), control2: CGPoint(x: 6.92, y: 21.7))
    body.addCurve(to: CGPoint(x: 21.05, y: 13.27), control1: CGPoint(x: 17.46, y: 21.45), control2: CGPoint(x: 21.42, y: 17.73))
    body.addCurve(to: CGPoint(x: 12.12, y: 6.57), control1: CGPoint(x: 20.74, y: 9.05), control2: CGPoint(x: 16.59, y: 6.08))
    body.closeSubpath()
    ctx.addPath(body)
    let leafL = CGMutablePath()
    leafL.move(to: CGPoint(x: 12.0, y: 6.82))
    leafL.addCurve(to: CGPoint(x: 6.92, y: 4.84), control1: CGPoint(x: 11.01, y: 4.84), control2: CGPoint(x: 9.02, y: 4.22))
    leafL.addCurve(to: CGPoint(x: 12.0, y: 6.82), control1: CGPoint(x: 8.28, y: 6.08), control2: CGPoint(x: 9.77, y: 6.82))
    leafL.closeSubpath()
    ctx.addPath(leafL)
    let leafR = CGMutablePath()
    leafR.move(to: CGPoint(x: 12.0, y: 6.82))
    leafR.addCurve(to: CGPoint(x: 17.08, y: 4.84), control1: CGPoint(x: 12.99, y: 4.84), control2: CGPoint(x: 14.98, y: 4.22))
    leafR.addCurve(to: CGPoint(x: 12.0, y: 6.82), control1: CGPoint(x: 15.72, y: 6.08), control2: CGPoint(x: 14.23, y: 6.82))
    leafR.closeSubpath()
    ctx.addPath(leafR)
    let stem = CGMutablePath()
    stem.move(to: CGPoint(x: 12.0, y: 6.94))
    stem.addCurve(to: CGPoint(x: 13.49, y: 2.98), control1: CGPoint(x: 11.75, y: 5.21), control2: CGPoint(x: 12.37, y: 3.97))
    ctx.addPath(stem)
    // The clock's hands.
    let hands = CGMutablePath()
    hands.move(to: CGPoint(x: 12.0, y: 9.92))
    hands.addLine(to: CGPoint(x: 12.0, y: 14.51))
    hands.addLine(to: CGPoint(x: 14.73, y: 16.55))
    ctx.addPath(hands)
    ctx.setLineWidth(1.9); ctx.strokePath()
}
/// `tile`: the part of the canvas the coloured tile fills (1 = edge to edge, for iPhone; the Mac tile is smaller and rounded).
func draw(size: Int, tile: CGFloat, rounded: Bool, alpha: Bool) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info)!
    let side = CGFloat(size) * tile, inset = (CGFloat(size) - side) / 2
    let rect = CGRect(x: inset, y: inset, width: side, height: side)
    ctx.saveGState()
    if rounded { ctx.addPath(CGPath(roundedRect: rect, cornerWidth: side * 0.2237, cornerHeight: side * 0.2237, transform: nil)); ctx.clip() } else { ctx.clip(to: rect) }
    let g = CGGradient(colorsSpace: cs, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
    ctx.restoreGState()
    let share: CGFloat = 0.78, s = side * share / 24, off = inset + (side - 24 * s) / 2
    ctx.translateBy(x: off, y: CGFloat(size) - off)   // flip so the 24 grid reads top-down like an SVG
    ctx.scaleBy(x: s, y: -s)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    symbol(ctx)
    return ctx.makeImage()!
}
let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
func write(_ img: CGImage, _ name: String) { try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name)) }
write(draw(size: 1024, tile: 1, rounded: false, alpha: false), "icon-1024.png")
for (name, px) in [("mac-16", 16), ("mac-16@2x", 32), ("mac-32", 32), ("mac-32@2x", 64), ("mac-128", 128), ("mac-128@2x", 256), ("mac-256", 256), ("mac-256@2x", 512), ("mac-512", 512), ("mac-512@2x", 1024)] {
    write(draw(size: px, tile: 0.805, rounded: true, alpha: true), name + ".png")
}
print("wrote icons to", dir.path)
