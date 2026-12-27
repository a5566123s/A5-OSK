import AppKit

// Draw every icon resolution at its native pixel size.
for pt in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = pt * factor
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let scale = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
        func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
        }
        let tile = shape(100, 100, 824, 824, 188)
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -14)
        shadow.shadowBlurRadius = 22
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.systemBlue.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(srgbRed: 0.18, green: 0.24, blue: 0.73, alpha: 1),
                   ending: NSColor(srgbRed: 0.42, green: 0.62, blue: 1, alpha: 1))!.draw(in: tile, angle: 65)
        NSColor.white.setFill()
        for row in 0...1 {
            let count = 5 - row
            for i in 0..<count {
                shape(222 + CGFloat(row * 60 + i * 120), 575 - CGFloat(row * 133), 100, 103, 24).fill()
            }
        }
        shape(342, 309, 340, 103, 28).fill()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(pt)x\(pt)" + (factor == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/A5OSK.iconset/" + name))
    }
}
