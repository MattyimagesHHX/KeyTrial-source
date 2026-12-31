import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640 * scale, pixelsHigh: 380 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(scale))
    transform.concat()
    NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 640, height: 380).fill()

    func centered(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight, gray: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(calibratedWhite: gray, alpha: 1)
        ])
        string.draw(at: NSPoint(x: (640 - string.size().width) / 2, y: y))
    }
    centered("KeyTrial", y: 326, size: 24, weight: .semibold, gray: 0.14)
    centered("拖动到右侧的应用程序文件夹，即可安装", y: 298, size: 13, weight: .regular, gray: 0.42)
    let symbol = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)!
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 32, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(calibratedWhite: 0.6, alpha: 1)])))!
    symbol.draw(in: NSRect(x: 297, y: 207, width: 46, height: 34))
    centered("安装后从“应用程序”打开 · 首次使用允许输入监控", y: 136, size: 11, weight: .regular, gray: 0.42)
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
