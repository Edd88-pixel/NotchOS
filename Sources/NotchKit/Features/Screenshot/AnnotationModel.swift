import AppKit
import ImageIO
import Observation
import SwiftUI

/// One pen stroke. Points are normalised to the image (0…1, origin top-left)
/// and the width is a fraction of the image width, so the stroke drawn on
/// screen and the one flattened into the PNG are the same.
nonisolated struct AnnotationStroke: Identifiable, Sendable {
    let id = UUID()
    var points: [CGPoint]
    let color: AnnotationColor
    let width: CGFloat

    /// Smooth path through the points (midpoint quadratic curves).
    func path(in rect: CGRect) -> Path {
        let mapped = points.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
        var path = Path()
        guard let first = mapped.first else { return path }
        path.move(to: first)
        if mapped.count == 1 {
            path.addLine(to: first)
            return path
        }
        for index in 1..<mapped.count {
            let previous = mapped[index - 1], current = mapped[index]
            let middle = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
            path.addQuadCurve(to: middle, control: previous)
        }
        path.addLine(to: mapped[mapped.count - 1])
        return path
    }
}

nonisolated enum AnnotationColor: String, CaseIterable, Identifiable, Sendable {
    case red, yellow, blue, white

    var id: String { rawValue }

    var nsColor: NSColor {
        switch self {
        case .red: .systemRed
        case .yellow: .systemYellow
        case .blue: .systemBlue
        case .white: .white
        }
    }

    var name: String {
        switch self {
        case .red: "Rouge"
        case .yellow: "Jaune"
        case .blue: "Bleu"
        case .white: "Blanc"
        }
    }
}

/// Pen widths in points on screen.
enum AnnotationWidth: CGFloat, CaseIterable, Identifiable {
    case thin = 3, medium = 5, thick = 9
    var id: CGFloat { rawValue }

    var name: String {
        switch self {
        case .thin: "Fin"
        case .medium: "Moyen"
        case .thick: "Épais"
        }
    }
}

@Observable
final class AnnotationModel {
    let image: NSImage
    /// The PNG on disk: flattening reads its pixels, never a downscaled NSImage.
    let sourceURL: URL
    private(set) var strokes: [AnnotationStroke] = []
    private(set) var current: AnnotationStroke?
    var color: AnnotationColor = .red
    var width: AnnotationWidth = .medium
    /// Shown next to the buttons when the annotation could not be written.
    var errorMessage: String?

    init(image: NSImage, sourceURL: URL) {
        self.image = image
        self.sourceURL = sourceURL
    }

    var hasChanges: Bool { !strokes.isEmpty }

    /// `point` is normalised; `displayWidth` is the image width on screen.
    func draw(to point: CGPoint, displayWidth: CGFloat) {
        // A stroke starts on the image; once started it may run past the edge.
        let inside = (0...1).contains(point.x) && (0...1).contains(point.y)
        guard current != nil || inside else { return }
        let clamped = CGPoint(x: min(max(point.x, 0), 1), y: min(max(point.y, 0), 1))
        if current == nil {
            current = AnnotationStroke(points: [clamped], color: color, width: width.rawValue / max(displayWidth, 1))
        } else {
            current?.points.append(clamped)
        }
    }

    func endStroke() {
        guard let current else { return }
        strokes.append(current)
        self.current = nil
    }

    func undo() { _ = strokes.popLast() }
    func clear() { strokes.removeAll() }

    /// The image with every stroke drawn into it, at its full resolution.
    func flattenedPNG() -> Data? {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = cgImage.width, height = cgImage.height
        // Same colour space as the capture (often Display P3), so nothing shifts.
        // An RGB source keeps its space; grey or indexed images are drawn in sRGB,
        // which an RGBA context accepts.
        let sourceSpace = cgImage.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        let space = sourceSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(cgImage, in: bounds)
        // Strokes use a top-left origin; flip once for the whole drawing.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for stroke in strokes {
            context.addPath(stroke.path(in: bounds).cgPath)
            context.setStrokeColor(stroke.color.nsColor.cgColor)
            context.setLineWidth(stroke.width * CGFloat(width))
            context.strokePath()
        }
        guard let result = context.makeImage() else { return nil }
        return PNGEncoding.data(result, dpi: PNGEncoding.dpi(of: sourceURL))
    }
}
