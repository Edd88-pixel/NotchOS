import AppKit
import Foundation
import Testing
@testable import NotchKit

struct TimeFormatTests {
    @Test(arguments: [(0.0, "0:00"), (42.9, "0:42"), (245, "4:05"), (3730, "1:02:10")])
    func clock(seconds: Double, expected: String) {
        #expect(TimeFormat.clock(seconds) == expected)
    }

    @Test func nonFiniteIsZero() {
        #expect(TimeFormat.clock(.infinity) == "0:00")
    }
}

struct ArtworkTintTests {
    @Test func violetFallsBackToWhite() {
        #expect(ArtworkTint.adjusted(.init(red: 0.5, green: 0.2, blue: 0.9)) == .white)
        #expect(ArtworkTint.adjusted(.init(red: 0.8, green: 0.1, blue: 0.7)) == .white)
    }

    @Test func greyFallsBackToWhite() {
        #expect(ArtworkTint.adjusted(.init(red: 0.3, green: 0.31, blue: 0.3)) == .white)
    }

    @Test func darkColourIsLiftedForBlack() {
        let tint = ArtworkTint.adjusted(.init(red: 0.3, green: 0.05, blue: 0.02))
        #expect(max(tint.red, tint.green, tint.blue) >= 0.85)
        #expect(tint.red > tint.blue)
    }
}

struct NowPlayingDecodingTests {
    @Test func decodesTrackWithoutArtworkChange() throws {
        let line = #"{"title":"Le chant des sirènes","artist":"Fréro Delavega","album":"A","duration":178.9,"elapsed":50.4,"rate":0,"playing":false,"timestamp":1000,"bundle":"com.spotify.client"}"#
        let update = try #require(NowPlayingUpdate(line: line))
        guard case let .track(track, playing) = update.content else { Issue.record("expected a track"); return }
        #expect(track.title == "Le chant des sirènes")
        #expect(track.sourceBundleID == "com.spotify.client")
        #expect(!playing)
        guard case .unchanged = update.artwork else { Issue.record("artwork should be unchanged"); return }
    }

    @Test func parentBundleWins() throws {
        let line = #"{"title":"Vidéo","bundle":"com.apple.WebKit.GPU","parentBundle":"com.apple.Safari","playing":true}"#
        let update = try #require(NowPlayingUpdate(line: line))
        guard case let .track(track, _) = update.content else { Issue.record("expected a track"); return }
        #expect(track.sourceBundleID == "com.apple.Safari")
    }

    @Test func emptyAndErrors() {
        guard case .empty = NowPlayingUpdate(line: #"{"empty":true}"#)?.content else { Issue.record("expected empty"); return }
        #expect(NowPlayingUpdate(line: #"{"error":"MediaRemote unavailable"}"#) == nil)
        #expect(NowPlayingUpdate(line: "not json") == nil)
    }

    @Test func positionAdvancesOnlyWhilePlaying() {
        let start = Date(timeIntervalSince1970: 0)
        let track = NowPlayingTrack(title: "t", artist: "", album: "", duration: 100, elapsed: 10,
                                    timestamp: start, rate: 1, sourceBundleID: nil)
        #expect(track.position(at: start.addingTimeInterval(5), playing: true) == 15)
        #expect(track.position(at: start.addingTimeInterval(5), playing: false) == 10)
        #expect(track.position(at: start.addingTimeInterval(500), playing: true) == 100)
    }
}

@MainActor
struct QuickTimerTests {
    @Test func pauseKeepsRemaining() async throws {
        let timer = QuickTimer()
        timer.start(300)
        #expect(timer.isRunning)
        timer.pause()
        let remaining = timer.remaining()
        #expect(remaining > 299 && remaining <= 300)
        try await Task.sleep(for: .milliseconds(50))
        #expect(timer.remaining() == remaining)
        timer.stop()
        #expect(!timer.isActive)
    }
}

struct NotchShapeTests {
    @Test func staysInsideItsRect() {
        let rect = CGRect(x: 0, y: 0, width: 600, height: 170)
        let bounds = NotchShape(topRadius: 12, bottomRadius: 24).path(in: rect).boundingRect
        #expect(bounds.minX >= 0 && bounds.maxX <= 600 && bounds.maxY <= 170)
    }

    @Test func clampsRadiiOnTinySurface() {
        let rect = CGRect(x: 0, y: 0, width: 20, height: 10)
        let bounds = NotchShape(topRadius: 12, bottomRadius: 24).path(in: rect).boundingRect
        #expect(bounds.width <= 20 && bounds.height <= 10)
    }
}

struct TimerFormatTests {
    @Test(arguments: [(300.0, "5 min"), (5400, "1 h 30"), (45, "45 s"), (3600, "1 h")])
    func presetLabels(seconds: Double, expected: String) {
        #expect(TimeFormat.duration(seconds) == expected)
    }
}

struct MediaSourceHistoryTests {
    func makeHistory() -> MediaSourceHistory {
        let defaults = UserDefaults(suiteName: "NotchOSTests.media.\(UUID().uuidString)")!
        return MediaSourceHistory(defaults: defaults, runningApps: [])
    }

    @Test func openPlayersAreOfferedBeforeTheyPlay() {
        let defaults = UserDefaults(suiteName: "NotchOSTests.media.\(UUID().uuidString)")!
        let history = MediaSourceHistory(defaults: defaults, runningApps: ["com.apple.Music", "com.apple.Safari"])
        #expect(history.sources.map(\.bundleID) == ["com.apple.Music"])
    }

    @Test func latestSourceComesFirstWithoutDuplicates() {
        let history = makeHistory()
        history.record(bundleID: "com.apple.Safari", title: "Vidéo")
        history.record(bundleID: "com.apple.finder", title: "Autre")
        history.record(bundleID: "com.apple.Safari", title: "Vidéo 2")
        #expect(history.sources.map(\.bundleID) == ["com.apple.Safari", "com.apple.finder"])
        #expect(history.sources.first?.lastTitle == "Vidéo 2")
    }

    @Test func othersExcludeTheCurrentSource() {
        let history = makeHistory()
        history.record(bundleID: "com.apple.finder", title: "A")
        history.record(bundleID: "com.apple.Safari", title: "B")
        #expect(history.others(than: "com.apple.Safari").map(\.bundleID) == ["com.apple.finder"])
    }

    @Test func onlySpotifyAndMusicResume() {
        let history = makeHistory()
        history.record(bundleID: "com.apple.Safari", title: "B")
        #expect(history.sources.first?.canResume == false)
    }
}

@MainActor
struct CaptureLibraryTests {
    func makePNG(width: Int = 40, height: Int = 20, at url: URL) throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    /// Discarded files are recorded instead of going to the real Trash.
    final class Bin { var urls: [URL] = [] }

    func makeLibrary(limit: Int = 30, bin: Bin = Bin()) throws -> (CaptureLibrary, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NotchOSTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let library = CaptureLibrary(folder: root.appendingPathComponent("Library"), limit: limit) { bin.urls.append($0) }
        return (library, root)
    }

    func addPNG(_ name: String, to library: CaptureLibrary, in root: URL, width: Int = 40, height: Int = 20) throws {
        let file = root.appendingPathComponent(name)
        try makePNG(width: width, height: height, at: file)
        library.add(fileAt: file)
    }

    @Test func beyondTheLimitTheOldestGoesToTheTrash() throws {
        let bin = Bin()
        let (library, root) = try makeLibrary(limit: 2, bin: bin)
        for name in ["1.png", "2.png", "3.png"] { try addPNG(name, to: library, in: root) }
        #expect(library.captures.map(\.url.lastPathComponent) == ["3.png", "2.png"])
        #expect(bin.urls.map(\.lastPathComponent) == ["1.png"])
    }

    @Test func deleteSendsToTheTrashAndSelectsTheNext() throws {
        let bin = Bin()
        let (library, root) = try makeLibrary(bin: bin)
        for name in ["a.png", "b.png"] { try addPNG(name, to: library, in: root) }
        library.discard(try #require(library.selected))
        #expect(bin.urls.map(\.lastPathComponent) == ["b.png"])
        #expect(library.selected?.url.lastPathComponent == "a.png")
    }

    @Test func strokesKeepTheirOrientationAndTheScreenResolution() throws {
        let (library, root) = try makeLibrary()
        let file = root.appendingPathComponent("retina.png")
        try makePNG(width: 40, height: 40, at: file)
        // Rewrite the source at 144 dpi, as screencapture does on a Retina screen.
        let source = try #require(NSBitmapImageRep(data: try Data(contentsOf: file))?.cgImage)
        try #require(PNGEncoding.data(source, dpi: 144)).write(to: file)
        library.add(fileAt: file)
        let capture = try #require(library.selected)
        let model = AnnotationModel(image: capture.image, sourceURL: capture.url)
        model.draw(to: CGPoint(x: 0.1, y: 0.1), displayWidth: 40)
        model.draw(to: CGPoint(x: 0.9, y: 0.1), displayWidth: 40)
        model.endStroke()
        #expect(library.replace(capture, with: try #require(model.flattenedPNG())))

        #expect(PNGEncoding.dpi(of: capture.url) == 144)
        let rep = try #require(NSBitmapImageRep(data: try Data(contentsOf: capture.url)))
        let top = try #require(rep.colorAt(x: 20, y: 4)?.usingColorSpace(.sRGB))
        let bottom = try #require(rep.colorAt(x: 20, y: 36)?.usingColorSpace(.sRGB))
        #expect(top.redComponent > 0.8 && top.alphaComponent > 0.8)
        #expect(bottom.alphaComponent < 0.2)
    }

    @Test func annotatingTheOldestKeepsTheOrderAfterARelaunch() throws {
        let (library, root) = try makeLibrary()
        try addPNG("old.png", to: library, in: root)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -3600)],
                                              ofItemAtPath: try #require(library.selected).url.path)
        try addPNG("new.png", to: library, in: root)
        let oldest = try #require(library.captures.last)
        let model = AnnotationModel(image: oldest.image, sourceURL: oldest.url)
        model.draw(to: CGPoint(x: 0.5, y: 0.5), displayWidth: 40)
        model.endStroke()
        #expect(library.replace(oldest, with: try #require(model.flattenedPNG())))
        let reopened = CaptureLibrary(folder: root.appendingPathComponent("Library"))
        #expect(reopened.captures.map(\.url.lastPathComponent) == ["new.png", "old.png"])
    }

    @Test func aStrokeCannotStartOutsideTheImage() {
        let model = AnnotationModel(image: NSImage(size: CGSize(width: 10, height: 10)), sourceURL: URL(fileURLWithPath: "/dev/null"))
        model.draw(to: CGPoint(x: -0.2, y: 0.5), displayWidth: 100)
        model.endStroke()
        #expect(!model.hasChanges)
    }

    @Test func newestCaptureComesFirstAndIsSelected() throws {
        let (library, root) = try makeLibrary()
        for name in ["a.png", "b.png"] {
            let file = root.appendingPathComponent(name)
            try makePNG(at: file)
            library.add(fileAt: file)
        }
        #expect(library.captures.map(\.url.lastPathComponent) == ["b.png", "a.png"])
        #expect(library.selected?.url.lastPathComponent == "b.png")
    }

    @Test func capturesSurviveARelaunch() throws {
        let (library, root) = try makeLibrary()
        let file = root.appendingPathComponent("kept.png")
        try makePNG(at: file)
        library.add(fileAt: file)
        let reopened = CaptureLibrary(folder: root.appendingPathComponent("Library"))
        #expect(reopened.captures.map(\.url.lastPathComponent) == ["kept.png"])
    }

    @Test func annotatedImageReplacesTheStoredOne() throws {
        let (library, root) = try makeLibrary()
        let file = root.appendingPathComponent("c.png")
        try makePNG(width: 40, height: 20, at: file)
        library.add(fileAt: file)
        let capture = try #require(library.selected)
        let model = AnnotationModel(image: capture.image, sourceURL: capture.url)
        model.draw(to: CGPoint(x: 0.1, y: 0.5), displayWidth: 40)
        model.draw(to: CGPoint(x: 0.9, y: 0.5), displayWidth: 40)
        model.endStroke()
        let png = try #require(model.flattenedPNG())
        library.replace(capture, with: png)

        let rep = try #require(NSBitmapImageRep(data: try Data(contentsOf: capture.url)))
        #expect(rep.pixelsWide == 40 && rep.pixelsHigh == 20)
        let middle = try #require(rep.colorAt(x: 20, y: 10)?.usingColorSpace(.sRGB))
        #expect(middle.redComponent > 0.8 && middle.greenComponent < 0.5)
    }
}

struct AnnotationStrokeTests {
    @Test func pathFollowsNormalisedPoints() {
        let stroke = AnnotationStroke(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)], color: .red, width: 0.01)
        let bounds = stroke.path(in: CGRect(x: 0, y: 0, width: 200, height: 100)).boundingRect
        #expect(bounds.minX == 0 && bounds.maxX == 200 && bounds.maxY == 100)
    }
}
