import AppKit
import SwiftUI

/// Opens the annotation editor for a capture. Closing keeps the strokes on the
/// capture in the notch; Copier and Enregistrer also copy or save it.
final class AnnotationWindowController: NSObject, NSWindowDelegate {
    private let library: CaptureLibrary
    /// Feedback on the notch once the window is gone ("Copiée", "Enregistrée").
    var onCopied: (() -> Void)?
    var onSaved: (() -> Void)?

    private var window: NSWindow?
    private var model: AnnotationModel?
    private var captureID: Capture.ID?

    init(library: CaptureLibrary) {
        self.library = library
    }

    func open(_ requested: Capture) {
        window?.close()
        // Read the capture again: closing a previous editor may just have rewritten it.
        guard let capture = library.capture(withID: requested.id) else { return }
        let model = AnnotationModel(image: capture.image, sourceURL: capture.url)
        self.model = model
        captureID = capture.id

        let editor = AnnotationEditor(
            model: model,
            onCopy: { [weak self] in self?.finish(copy: true) },
            onSave: { [weak self] in self?.finish(copy: false) },
            onClose: { [weak self] in self?.window?.close() }
        )
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.contentSize(for: capture.image.size)),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        // Accepts the first click, so the first stroke is never spent activating the window.
        window.contentView = NotchHostingView(rootView: editor)
        window.title = "Annoter la capture"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = CGSize(width: 520, height: 380)
        window.center()
        self.window = window
        NSApp.activate()
        window.orderFrontRegardless()
        window.makeKey()
    }

    /// Échap, ⌘W or the close button: the strokes must be written first; if
    /// that fails the window stays open with the error instead of losing them.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        applyStrokes()
    }

    func windowWillClose(_ notification: Notification) {
        model = nil
        captureID = nil
    }

    /// Writes the strokes, then copies or saves. On failure the window stays
    /// open with the error: never an unannotated image presented as done.
    private func finish(copy: Bool) {
        guard applyStrokes(), let capture = library.capture(withID: captureID) else { return }
        if copy {
            library.copy(capture)
            window?.close()
            onCopied?()
        } else if library.save(capture) != nil {
            window?.close()
            onSaved?()
        } else {
            model?.errorMessage = library.lastError
        }
    }

    @discardableResult
    private func applyStrokes() -> Bool {
        guard let model, model.hasChanges else { return true }
        guard let png = model.flattenedPNG(), let capture = library.capture(withID: captureID),
              library.replace(capture, with: png) else {
            model.errorMessage = "Impossible d’enregistrer l’annotation."
            return false
        }
        model.clear()
        return true
    }

    /// The capture at up to 78 % of the screen, plus room for both bars.
    private static func contentSize(for imageSize: CGSize) -> CGSize {
        let visible = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        let chrome = CGSize(width: 40, height: 140)
        let maxImage = CGSize(width: visible.width * 0.78 - chrome.width, height: visible.height * 0.78 - chrome.height)
        let scale = min(1, maxImage.width / max(imageSize.width, 1), maxImage.height / max(imageSize.height, 1))
        return CGSize(width: max(imageSize.width * scale + chrome.width, 520),
                      height: max(imageSize.height * scale + chrome.height, 380))
    }
}
