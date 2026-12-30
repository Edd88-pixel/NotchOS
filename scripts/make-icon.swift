// Draws the NotchOS app icon: a light screen with the black island hanging
// from its top edge. Usage: swift make-icon.swift <output.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func notchPath(_ rect: CGRect, top: CGFloat, bottom: CGFloat) -> CGPath {
    // Same geometry as NotchShape, in a flipped (top-left origin) space.
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.minX, y: rect.minY))
    path.addQuadCurve(to: CGPoint(x: rect.minX + top, y: rect.minY + top), control: CGPoint(x: rect.minX + top, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
    path.addQuadCurve(to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY), control: CGPoint(x: rect.minX + top, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom), control: CGPoint(x: rect.maxX - top, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - top, y: rect.minY))
    path.closeSubpath()
    return path
}

func draw(size: Int) -> Data {
    let s = CGFloat(size) / 1024
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: s, y: -s)

    // Body: macOS icon grid, 824 pt squircle-ish rounded square with a soft drop shadow.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.35))
    context.addPath(CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil))
    context.setFillColor(color(0x0B0B0C))
    context.fillPath()
    context.restoreGState()

    // Screen.
    let screen = body.insetBy(dx: 34, dy: 34)
    let screenPath = CGPath(roundedRect: screen, cornerWidth: 152, cornerHeight: 152, transform: nil)
    context.saveGState()
    context.addPath(screenPath)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(0xF4F4F6), color(0xD6D7DC)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: screen.minY), end: CGPoint(x: 0, y: screen.maxY), options: [])

    // The island.
    let island = CGRect(x: 512 - 250, y: screen.minY, width: 500, height: 236)
    context.addPath(notchPath(island, top: 34, bottom: 92))
    context.setFillColor(color(0x000000))
    context.fillPath()

    // Compact music: artwork tile on the left, level bars on the right.
    let tile = CGRect(x: island.minX + 92, y: island.minY + 74, width: 96, height: 96)
    context.addPath(CGPath(roundedRect: tile, cornerWidth: 24, cornerHeight: 24, transform: nil))
    context.setFillColor(color(0xFFFFFF, 0.9))
    context.fillPath()
    let heights: [CGFloat] = [52, 86, 40, 70]
    for (index, height) in heights.enumerated() {
        let bar = CGRect(x: island.maxX - 196 + CGFloat(index) * 30, y: tile.midY - height / 2, width: 16, height: height)
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 8, cornerHeight: 8, transform: nil))
        context.setFillColor(color(0xFFFFFF, 0.9))
        context.fillPath()
    }
    context.restoreGState()

    let image = context.makeImage()!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try! draw(size: points * scale).write(to: output.appendingPathComponent(name))
    }
}
