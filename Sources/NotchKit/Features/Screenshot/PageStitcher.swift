import Foundation
import CoreGraphics

nonisolated enum PageError: LocalizedError {
    case small, limit, image

    var errorDescription: String? {
        switch self {
        case .small: "Zone trop petite."
        case .limit: "Page trop longue."
        case .image: "Image illisible."
        }
    }
}

/// Keep completed rows only, plus the latest viewport. A seam inside the
/// overlap leaves fixed headers at the top and fixed footers at the bottom.
actor PageStitcher {
    private var rows = Data()
    private var previous: [Int] = []
    private var width = 0
    private var height = 0
    private let columns = 48
    private let format = CGImageAlphaInfo.premultipliedLast.rawValue
    private let space = CGColorSpaceCreateDeviceRGB()

    func append(_ image: CGImage) throws -> Int? {
        guard image.width >= 96, image.height >= 160 else { throw PageError.small }
        if rows.isEmpty {
            width = image.width
            height = image.height
        }
        guard image.width == width, image.height == height else { throw PageError.image }
        let strideBytes = width * 4
        var pixels = Data(count: height * strideBytes)
        let sample = try pixels.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) -> [Int] in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: strideBytes,
                                          space: space, bitmapInfo: format) else { throw PageError.image }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var result = [Int]()
            result.reserveCapacity(columns * height)
            for y in 0..<height {
                for x in 1...columns {
                    let i = y * strideBytes + (x * width / (columns + 1)) * 4
                    result.append((Int(bytes[i]) + 2 * Int(bytes[i+1]) + Int(bytes[i+2])) / 4)
                }
            }
            return result
        }
        if rows.isEmpty {
            rows = pixels
            previous = sample
            return height
        }
        guard let shift = displacement(sample) else { return nil }
        let total = rows.count / strideBytes + shift
        guard shift > 0 else { return total }
        guard total <= 32_000, total * width <= 64_000_000 else { throw PageError.limit }
        let seam = (height - shift) / 2
        rows.removeLast((height - shift - seam) * strideBytes)
        rows.append(pixels.suffix(from: seam * strideBytes))
        previous = sample
        return total
    }

    // Compare the overlapping region away from fixed bars. A large jump or
    // ambiguous match must not advance the reference frame.
    private func displacement(_ sample: [Int]) -> Int? {
        if previous == sample { return 0 }
        let start = height / 8
        let count = 96 * columns
        var best = count * 6
        var winner: Int?
        var runnerUp = Int.max
        for delta in 0...height * 3 / 7 {
            var error = 0
            let span = height - 2 * start - delta
            for line in 0..<96 {
                let y = start + line * span / 96
                let offset = y * columns
                for i in offset..<(offset + columns) {
                    error += abs(previous[i + delta * columns] - sample[i])
                }
                if error > best + count / 8 { break }
            }
            if delta == 0 && error == 0 { return 0 }
            if error < best {
                runnerUp = best
                best = error
                winner = delta
            } else {
                runnerUp = min(runnerUp, error)
            }
        }
        guard winner == 0 || runnerUp - best > count / 16 else { return nil }
        return winner
    }

    func save(to url: URL, dpi: CGFloat) throws {
        guard width > 0, let provider = CGDataProvider(data: rows as CFData),
              let image = CGImage(width: width, height: rows.count / (4 * width),
                                  bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * width,
                                  space: space, bitmapInfo: CGBitmapInfo(rawValue: format),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let data = PNGEncoding.data(image, dpi: dpi) else { throw PageError.image }
        try data.write(to: url, options: .atomic)
    }
}
