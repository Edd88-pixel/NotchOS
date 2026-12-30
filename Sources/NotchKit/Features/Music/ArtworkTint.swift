import CoreGraphics
import ImageIO
import SwiftUI

/// Accent sampled from album artwork for the playback indicator.
/// The panel stays neutral: the tint is lifted so it reads on black, and
/// violet/magenta hues fall back to white.
nonisolated enum ArtworkTint {
    struct RGB: Sendable, Equatable {
        var red: Double, green: Double, blue: Double
        static let white = RGB(red: 1, green: 1, blue: 1)
        var color: Color { Color(red: red, green: green, blue: blue) }
    }

    static func sample(_ data: Data) -> RGB {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 24,
              ] as CFDictionary)
        else { return .white }

        let size = 8
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let context = CGContext(
            data: &pixels, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return .white }
        context.draw(thumbnail, in: CGRect(x: 0, y: 0, width: size, height: size))

        // Weight saturated pixels more so a small colourful subject wins over a grey background.
        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255, g = Double(pixels[index + 1]) / 255, b = Double(pixels[index + 2]) / 255
            let saturation = max(r, g, b) - min(r, g, b)
            let w = 0.15 + saturation
            red += r * w; green += g * w; blue += b * w; weight += w
        }
        return adjusted(RGB(red: red / weight, green: green / weight, blue: blue / weight))
    }

    static func adjusted(_ rgb: RGB) -> RGB {
        var (hue, saturation, brightness) = hsb(rgb)
        let degrees = hue * 360
        if saturation < 0.18 || (degrees > 250 && degrees < 335) { return .white }
        saturation = min(saturation, 0.7)
        brightness = max(brightness, 0.85)
        return fromHSB(hue, saturation, brightness)
    }

    private static func hsb(_ c: RGB) -> (Double, Double, Double) {
        let maxV = max(c.red, c.green, c.blue), minV = min(c.red, c.green, c.blue), delta = maxV - minV
        var hue = 0.0
        if delta > 0 {
            if maxV == c.red { hue = ((c.green - c.blue) / delta).truncatingRemainder(dividingBy: 6) }
            else if maxV == c.green { hue = (c.blue - c.red) / delta + 2 }
            else { hue = (c.red - c.green) / delta + 4 }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        return (hue, maxV == 0 ? 0 : delta / maxV, maxV)
    }

    private static func fromHSB(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        let i = floor(h * 6), f = h * 6 - i
        let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
        switch Int(i) % 6 {
        case 0: return RGB(red: v, green: t, blue: p)
        case 1: return RGB(red: q, green: v, blue: p)
        case 2: return RGB(red: p, green: v, blue: t)
        case 3: return RGB(red: p, green: q, blue: v)
        case 4: return RGB(red: t, green: p, blue: v)
        default: return RGB(red: v, green: p, blue: q)
        }
    }
}
