import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// PNG files that keep their screen resolution. NSBitmapImageRep writes 72 dpi,
/// so a Retina capture pasted elsewhere would appear twice its size.
nonisolated enum PNGEncoding {
    static func data(_ image: CGImage, dpi: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Resolution recorded in an image file; screencapture writes 144 on Retina.
    static func dpi(of url: URL) -> CGFloat {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let dpi = properties[kCGImagePropertyDPIWidth] as? Double
        else { return 72 }
        return CGFloat(dpi)
    }
}
