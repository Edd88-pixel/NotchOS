import AppKit
import Testing
@testable import NotchKit

struct PageStitcherTests {
    private func frame(_ start: Int, height: Int = 400) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 200, height: height, bitsPerComponent: 8,
                                             bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for row in 0..<height {
            let index = row < 32 || row >= height - 32 ? 0 : row + start
            let value = CGFloat((index * 79 + index * index) % 251) / 255
            context.setFillColor(red: value, green: value, blue: value, alpha: 1)
            context.fill(CGRect(x: 0, y: height - row - 1, width: 200, height: 1))
        }
        return try #require(context.makeImage())
    }

    @Test func joinsNativeRowsWithFixedBarsAndPartialLastStep() async throws {
        let stitcher = PageStitcher()
        for start in [0, 120, 240, 360, 379, 379] {
            let result = try await stitcher.append(frame(start))
            #expect(result == 400 + start)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try await stitcher.save(to: url, dpi: 144)
        defer { try? FileManager.default.removeItem(at: url) }
        let output = try #require(NSBitmapImageRep(data: try Data(contentsOf: url)))
        #expect(output.pixelsHigh == 779)
        #expect(output.pixelsWide == 200)
        #expect(abs(PNGEncoding.dpi(of: url) - 144) < 1)
        let expected = NSBitmapImageRep(cgImage: try frame(0, height: 779))
        for row in 0..<779 {
            #expect(output.colorAt(x: 20, y: row)?.redComponent == expected.colorAt(x: 20, y: row)?.redComponent)
        }
    }

    @Test func rejectsLostOverlapAndSmallRegions() async throws {
        let stitcher = PageStitcher()
        await #expect(throws: PageError.small) { try await stitcher.append(frame(0, height: 80)) }
        _ = try await stitcher.append(frame(0))
        let gap = try await stitcher.append(frame(200))
        #expect(gap == nil)
    }
}
