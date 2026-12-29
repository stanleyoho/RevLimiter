import AppKit

enum MenuBarGlyph {
    private static let width: CGFloat = 18
    private static let height: CGFloat = 18

    /// Template copy for the menu bar (system tints it).
    @MainActor static let templateImage: NSImage = makeImage(template: true)
    /// White copy for the dark pill background.
    @MainActor static let whiteImage: NSImage = makeImage(template: false)

    @MainActor static func image(template: Bool) -> NSImage { template ? templateImage : whiteImage }

    private static func makeImage(template: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { @Sendable _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            ctx.translateBy(x: width / 2 - 8.9, y: height / 2 - 9)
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
            ctx.setFillColor(CGColor(gray: template ? 0 : 1, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()
            return true
        }
        image.isTemplate = template
        return image
    }
}
