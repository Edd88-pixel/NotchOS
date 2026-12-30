import AppKit
import Observation
import OSLog

struct Capture: Identifiable, Equatable {
    let id: URL
    var image: NSImage
    let date: Date

    var url: URL { id }
}

/// Captures kept in the notch, newest first, across launches. Files live in
/// Application Support; "Enregistrer" puts a copy where macOS saves screenshots.
@Observable
final class CaptureLibrary {
    private(set) var captures: [Capture] = []
    var selectedID: Capture.ID?
    private(set) var lastError: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let limit: Int
    /// How a capture leaves the library: the Trash, so nothing is lost for good.
    @ObservationIgnored private let discardFile: (URL) -> Void
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "Captures")

    init(folder: URL = CaptureLibrary.defaultFolder, limit: Int = 30,
         discardFile: @escaping (URL) -> Void = { NSWorkspace.shared.recycle([$0]) }) {
        self.folder = folder
        self.limit = limit
        self.discardFile = discardFile
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    var selected: Capture? { captures.first { $0.id == selectedID } ?? captures.first }

    func capture(withID id: Capture.ID?) -> Capture? { captures.first { $0.id == id } }

    /// Moves a fresh capture file into the library and selects it.
    func add(fileAt source: URL) {
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            log.error("Cannot store capture: \(error.localizedDescription, privacy: .public)")
            lastError = "Impossible de conserver la capture."
            return
        }
        guard let image = NSImage(contentsOf: destination) else { return }
        captures.insert(Capture(id: destination, image: image, date: .now), at: 0)
        selectedID = destination
        lastError = nil
        // Beyond the limit the oldest go to the Trash, never straight to oblivion.
        while captures.count > limit, let oldest = captures.popLast() {
            discardFile(oldest.url)
        }
    }

    /// Replaces the image of a capture after annotation. Keeps its creation
    /// date so the order of the strip survives a relaunch.
    @discardableResult
    func replace(_ capture: Capture, with png: Data) -> Bool {
        guard let index = captures.firstIndex(where: { $0.id == capture.id }), let image = NSImage(data: png) else {
            return false
        }
        let created = (try? FileManager.default.attributesOfItem(atPath: capture.url.path))?[.creationDate] as? Date
        do {
            try png.write(to: capture.url, options: .atomic)
            if let created {
                try? FileManager.default.setAttributes([.creationDate: created], ofItemAtPath: capture.url.path)
            }
            captures[index].image = image
            lastError = nil
            return true
        } catch {
            lastError = "Impossible d’enregistrer l’annotation."
            return false
        }
    }

    /// PNG for apps that paste images, the file for those that take files. No
    /// TIFF: a full Retina screen would weigh ~60 MB and stall the copy.
    func copy(_ capture: Capture) {
        let item = NSPasteboardItem()
        if let png = try? Data(contentsOf: capture.url) { item.setData(png, forType: .png) }
        item.setString(capture.url.absoluteString, forType: .fileURL)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
    }

    /// A copy goes where macOS saves screenshots; the capture stays here.
    @discardableResult
    func save(_ capture: Capture) -> URL? {
        let destination = CaptureLibrary.screenshotsFolder().appendingPathComponent(capture.url.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: capture.url, to: destination)
            lastError = nil
            return destination
        } catch {
            lastError = "Impossible d’enregistrer la capture."
            return nil
        }
    }

    func openInPreview(_ capture: Capture) {
        guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else { return }
        NSWorkspace.shared.open([capture.url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
    }

    func canAirDrop(_ capture: Capture) -> Bool {
        NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: [capture.url]) ?? false
    }

    func airDrop(_ capture: Capture) {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [capture.url])
    }

    /// Explicit "Supprimer": to the Trash, so it can still be recovered.
    func discard(_ capture: Capture) {
        discardFile(capture.url)
        captures.removeAll { $0.id == capture.id }
        if selectedID == capture.id { selectedID = captures.first?.id }
    }

    /// A capture dragged to the Finder may have been moved away: drop what is gone.
    func forgetMissingFiles() {
        captures.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
        if capture(withID: selectedID) == nil { selectedID = captures.first?.id }
    }

    // MARK: Files

    static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchOS/Captures", isDirectory: true)
    }

    static func screenshotsFolder() -> URL {
        if let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    private func load() {
        let keys: [URLResourceKey] = [.creationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        captures = files
            .filter { $0.pathExtension.lowercased() == "png" }
            .compactMap { url in
                guard let image = NSImage(contentsOf: url) else { return nil }
                let date = (try? url.resourceValues(forKeys: Set(keys)).creationDate) ?? .distantPast
                return Capture(id: url, image: image, date: date)
            }
            .sorted { $0.date > $1.date }
        selectedID = captures.first?.id
    }
}
