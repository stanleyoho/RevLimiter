// Renders the Revlimiter app icon into an .iconset directory.
// Usage: swift scripts/make-icon.swift <iconset-dir>
// Each size is drawn natively from the 1024-unit artwork (not downsampled) so
// small sizes keep crisp strokes. Run via scripts/make-icon.sh.
import AppKit

let sizes: [(name: String, px: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
               colors: stops.map { $0.1 } as CFArray,
               locations: stops.map { $0.0 })!
}

let padded: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]

func draw(_ ctx: CGContext, pixels: Int) {
    // Work in 1024-unit, top-left-origin coordinates.
    let s = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: s, y: -s)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(0, color(0xFF5A5F)), (1, color(0xB3122A))]),
        start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: padded)
    ctx.restoreGState()

    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 32.96, y: -32.96)
    ctx.translateBy(x: -8.9, y: -9)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 1.4, y: 1.2))
    path.addLine(to: CGPoint(x: 6, y: 1.2))
    path.addLine(to: CGPoint(x: 6, y: 13.9))
    path.addLine(to: CGPoint(x: 8.3, y: 13.9))
    path.addLine(to: CGPoint(x: 8.3, y: 7.7))
    path.addLine(to: CGPoint(x: 11.4, y: 7.7))
    path.addArc(center: CGPoint(x: 11.4, y: 12.25), radius: 4.55,
                startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
    path.addLine(to: CGPoint(x: 1.4, y: 16.8))
    path.closeSubpath()

    path.move(to: CGPoint(x: 8.3, y: 5.5))
    path.addLine(to: CGPoint(x: 13.1, y: 5.5))
    path.addLine(to: CGPoint(x: 16.4, y: 1.2))
    path.addLine(to: CGPoint(x: 11.5, y: 1.2))
    path.closeSubpath()

    ctx.addPath(path)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <iconset-dir>\n".utf8))
    exit(2)
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

for (name, px) in sizes {
    // Explicit pixel-sized bitmap: avoids NSImage point/DPI scaling.
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let gc = NSGraphicsContext(bitmapImageRep: rep)
    else { fatalError("cannot create bitmap for \(name)") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = gc
    draw(gc.cgContext, pixels: px)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("png encode failed for \(name)")
    }
    try png.write(to: outDir.appendingPathComponent("\(name).png"))
}
