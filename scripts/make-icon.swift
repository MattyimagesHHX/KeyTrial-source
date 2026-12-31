import AppKit

// Original geometric keyboard made of rounded rectangles, without an SF Symbol.
let output = CommandLine.arguments[1]
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current?.shouldAntialias = true
let base = NSRect(x: 48, y: 48, width: 928, height: 928)
NSColor(calibratedRed: 0.30, green: 0.40, blue: 0.54, alpha: 1).setFill()
NSBezierPath(roundedRect: base, xRadius: 208, yRadius: 208).fill()
NSColor(calibratedWhite: 1, alpha: 0.35).setStroke()
let rim = NSBezierPath(roundedRect: base.insetBy(dx: 2, dy: 2), xRadius: 206, yRadius: 206)
rim.lineWidth = 4
rim.stroke()
NSColor.white.setStroke()
let outline = NSBezierPath(roundedRect: NSRect(x: 202, y: 325, width: 620, height: 378), xRadius: 70, yRadius: 70)
outline.lineWidth = 27
outline.stroke()
NSColor.white.setFill()
for y in [569, 485] {
    for x in [266, 365, 464, 563, 662] {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 64, height: 50), xRadius: 15, yRadius: 15).fill()
    }
}
NSBezierPath(roundedRect: NSRect(x: 266, y: 402, width: 110, height: 50), xRadius: 15, yRadius: 15).fill()
NSBezierPath(roundedRect: NSRect(x: 402, y: 402, width: 215, height: 50), xRadius: 15, yRadius: 15).fill()
NSBezierPath(roundedRect: NSRect(x: 643, y: 402, width: 83, height: 50), xRadius: 15, yRadius: 15).fill()
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
