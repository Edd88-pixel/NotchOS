import AppKit
import Testing
@testable import NotchKit

@MainActor
struct VideoTests {
    @Test func modesMatchScreenshots() {
        #expect(CaptureService.Mode.allCases.map(\.title) == ["Zone", "Fenêtre", "Écran"])
        #expect(NotchPage.allCases == [.music, .shelf, .video, .capture, .utilities])
    }

    @Test func reverseDragIsClippedToDisplay() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let region = AreaSelection.region(from: CGPoint(x: 620, y: 360), to: CGPoint(x: -12, y: 60), bounds: bounds)
        #expect(region == CGRect(x: 0, y: 60, width: 620, height: 300))
        #expect(AreaSelection.region(from: .zero, to: .zero, bounds: bounds).isEmpty)
    }

    @Test func retinaCropAndLargeDisplay() throws {
        let crop = try VideoSource.pixelSize(CGSize(width: 601, height: 341), scale: 2)
        #expect(crop == CGSize(width: 1202, height: 682))
        let large = try VideoSource.pixelSize(CGSize(width: 3840, height: 2160), scale: 1)
        #expect(large == CGSize(width: 2560, height: 1440))
        let odd = try VideoSource.pixelSize(CGSize(width: 701, height: 501), scale: 1)
        #expect(odd == CGSize(width: 700, height: 500))
    }

    @Test func rejectsInvalidSources() {
        for size in [CGSize.zero, CGSize(width: 4, height: 150), CGSize(width: CGFloat.infinity, height: 120)] {
            #expect(throws: VideoError.self) { try VideoSource.pixelSize(size, scale: 2) }
        }
    }

    @Test func clipboardUsesFileAndPreservesItOnFailure() throws {
        let recorder = VideoRecorder()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
        try Data([1]).write(to: url)
        #expect(recorder.copy(url, to: board))
        #expect(board.string(forType: .fileURL) == url.absoluteString)
        let changes = board.changeCount
        try FileManager.default.removeItem(at: url)
        #expect(!recorder.copy(url, to: board))
        #expect(board.changeCount == changes)
        #expect(recorder.message != nil)
    }
}
