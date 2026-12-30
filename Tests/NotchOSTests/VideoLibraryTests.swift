import AppKit
import Testing
@testable import NotchKit

@MainActor
struct VideoLibraryTests {
    @Test func loadsOnlyRecordingsAndKeepsSelection() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        var library = VideoLibrary()
        try library.refresh(in: folder)
        #expect(library.selected == nil)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = folder.appending(path: "NotchOS 2026-12-12T14-14-37.328.mp4")
        let second = folder.appending(path: "NotchOS 2026-12-12T14-14-38.003.mp4")
        for url in [first, second, folder.appending(path: "other.mp4"), folder.appending(path: "NotchOS broken.mp4")] {
            try Data([1]).write(to: url)
        }
        try Data().write(to: folder.appending(path: "NotchOS 2026-12-12T14-14-39.003.mp4"))
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "NotchOS 2026-12-12T14-14-40.003.mp4"),
                                                   withDestinationURL: first)
        try library.refresh(in: folder)
        #expect(library.clips.map(\.url) == [second, first])
        library.move(by: 1)
        try library.refresh(in: folder)
        #expect(library.selected?.url == first)
        try FileManager.default.removeItem(at: first)
        try library.refresh(in: folder)
        #expect(library.selected?.url == second)
        #expect(library.index == 0)
    }

    @Test func navigationAndRemovalStayOnTheDisplayedClip() {
        var library = VideoLibrary()
        let first = VideoLibrary.recording(at: Date(timeIntervalSince1970: 1))
        let second = VideoLibrary.recording(at: Date(timeIntervalSince1970: 2))
        library.insert(first)
        library.insert(second)
        library.move(by: -1)
        #expect(library.selected == second)
        library.move(by: 1)
        library.move(by: 1)
        #expect(library.selected == first)
        library.remove(second.url)
        #expect(library.clips.count == 2)
        library.remove(first.url)
        #expect(library.selected == second)
        library.remove(second.url)
        #expect(library.selected == nil)
    }

    @Test func movesOnlyOncePerHorizontalGesture() {
        var swipe = VideoSwipe()
        #expect(swipe.consume(delta: -6, phase: .began) == nil)
        #expect(swipe.consume(delta: -20, phase: .changed) == 1)
        #expect(swipe.consume(delta: -60, phase: .changed) == nil)
        #expect(swipe.consume(delta: 0, phase: .ended) == nil)
        #expect(swipe.consume(delta: 30, phase: .began) == -1)
        #expect(swipe.consume(delta: 0, phase: .cancelled) == nil)
    }
}
