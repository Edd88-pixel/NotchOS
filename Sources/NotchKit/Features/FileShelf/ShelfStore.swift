import AppKit
import Observation
import QuickLookThumbnailing
import UniformTypeIdentifiers

struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    /// The file was written by NotchOS (dragged image data) and is ours to delete.
    let isOwnedCopy: Bool

    var name: String { url.lastPathComponent }
}

/// Temporary holding area for files dragged onto the notch. Items keep a
/// reference to the original file; only raw dragged data is written to disk.
@Observable
final class ShelfStore {
    private(set) var items: [ShelfItem] = []
    private(set) var thumbnails: [ShelfItem.ID: NSImage] = [:]
    var selection: ShelfItem.ID?

    static let acceptedTypes: [UTType] = [.fileURL, .image]

    var selectedItem: ShelfItem? { items.first { $0.id == selection } ?? items.last }

    func add(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                _ = provider.loadObject(ofClass: NSURL.self) { [weak self] object, _ in
                    guard let url = object as? URL else { return }
                    Task { @MainActor in self?.insert(url, ownedCopy: false) }
                }
            } else if provider.canLoadObject(ofClass: NSImage.self) {
                accepted = true
                _ = provider.loadDataRepresentation(for: .png) { [weak self] data, _ in
                    guard let data else { return }
                    Task { @MainActor in self?.insertImageData(data) }
                }
            }
        }
        return accepted
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        thumbnails[item.id] = nil
        if selection == item.id { selection = items.last?.id }
        if item.isOwnedCopy { try? FileManager.default.removeItem(at: item.url) }
    }

    func exists(_ item: ShelfItem) -> Bool {
        FileManager.default.fileExists(atPath: item.url.path)
    }

    func open(_ item: ShelfItem) {
        NSWorkspace.shared.open(item.url)
    }

    func copy(_ item: ShelfItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item.url as NSURL])
    }

    func canAirDrop(_ item: ShelfItem) -> Bool {
        NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: [item.url]) ?? false
    }

    func airDrop(_ item: ShelfItem) {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [item.url])
    }

    func preview(_ item: ShelfItem) {
        QuickLookPresenter.shared.show(item.url)
    }

    private func insert(_ url: URL, ownedCopy: Bool) {
        guard !items.contains(where: { $0.url == url }) else { return }
        let item = ShelfItem(url: url, isOwnedCopy: ownedCopy)
        items.append(item)
        selection = item.id
        loadThumbnail(for: item)
    }

    private func insertImageData(_ data: Data) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchOS Shelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'à' HH.mm.ss"
        let url = folder.appendingPathComponent("Image \(formatter.string(from: .now)).png")
        guard (try? data.write(to: url)) != nil else { return }
        insert(url, ownedCopy: true)
    }

    private func loadThumbnail(for item: ShelfItem) {
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url, size: CGSize(width: 96, height: 96),
            scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let image = representation?.nsImage else { return }
            Task { @MainActor in self?.thumbnails[item.id] = image }
        }
    }
}
