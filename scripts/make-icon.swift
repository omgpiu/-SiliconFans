import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func render(size: Int) -> Data {
    let pixels = CGFloat(size)
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

    let inset = pixels * 0.1
    let tile = NSRect(x: inset, y: inset, width: pixels - inset * 2, height: pixels - inset * 2)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)
    NSGradient(
        starting: NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.27, alpha: 1),
        ending: NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.11, alpha: 1)
    )!.draw(in: shape, angle: -90)

    let configuration = NSImage.SymbolConfiguration(pointSize: tile.width * 0.55, weight: .regular)
        .applying(.init(paletteColors: [NSColor(calibratedRed: 0.35, green: 0.85, blue: 1, alpha: 1)]))
    if let symbol = NSImage(systemSymbolName: "fan.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)
    {
        let origin = NSPoint(x: tile.midX - symbol.size.width / 2, y: tile.midY - symbol.size.height / 2)
        symbol.draw(in: NSRect(origin: origin, size: symbol.size))
    }

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: output.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: output.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
