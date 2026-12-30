import AppKit
import Observation

/// Actions that cross features: they need the presentation coordinator.
@Observable
final class NotchActions {
    @ObservationIgnored private weak var hover: HoverCoordinator?
    @ObservationIgnored private let state: NotchState
    @ObservationIgnored private let capture: CaptureService
    @ObservationIgnored private let library: CaptureLibrary
    @ObservationIgnored private let annotation: AnnotationWindowController
    @ObservationIgnored private let timer: QuickTimer
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let captureFlight = CaptureFlight()
    @ObservationIgnored private let showSettings: () -> Void
    private(set) var isCapturing = false

    init(hover: HoverCoordinator, state: NotchState, capture: CaptureService, library: CaptureLibrary,
         timer: QuickTimer, settings: AppSettings, showSettings: @escaping () -> Void) {
        self.hover = hover
        self.state = state
        self.capture = capture
        self.library = library
        annotation = AnnotationWindowController(library: library)
        annotation.onCopied = { [state] in state.show(.captureCopied, for: .seconds(1.6)) }
        annotation.onSaved = { [state] in state.show(.captureSaved, for: .seconds(2)) }
        self.timer = timer
        self.settings = settings
        self.showSettings = showSettings
        state.video.onCompletion = { [weak hover] in
            hover?.open(page: .video, pinned: true)
        }
    }

    func show(_ page: NotchPage) { hover?.show(page: page) }
    func surfaceHoverChanged() { hover?.surfaceHoverChanged() }
    func close() { hover?.close() }

    func startVideo(_ mode: CaptureService.Mode) {
        guard state.video.phase == .idle else { return }
        capture.refreshPermission()
        guard capture.hasPermission else {
            capture.requestPermission()
            return
        }
        hover?.close()
        hover?.isSuspended = true
        Task {
            defer { hover?.isSuspended = false }
            await state.video.start(mode, frame: state.geometry.screenFrame)
        }
    }

    func copyVideo(_ url: URL) {
        guard state.video.copy(url) else { return }
        hover?.close()
        state.show(.captureCopied, for: .seconds(1.6))
    }

    func openSettings() {
        hover?.close()
        showSettings()
    }

    /// The surface folds away first so it never appears in the capture, then
    /// comes back pinned with the preview.
    func startCapture(_ mode: CaptureService.Shot) {
        guard !isCapturing else { return }
        guard capture.hasPermission else {
            capture.requestPermission()
            return
        }
        isCapturing = true
        hover?.close()
        hover?.isSuspended = true
        Task { [self] in
            try? await Task.sleep(for: .milliseconds(280))
            let screen = NSScreen.screens.first { $0.frame == state.geometry.screenFrame }
            let file = if let screen { await capture.capture(mode, on: screen) } else { URL?.none }
            isCapturing = false
            hover?.isSuspended = false
            guard let file else {
                if capture.lastError != nil { hover?.open(page: .capture, pinned: true) }
                return
            }
            library.add(fileAt: file)
            guard library.lastError == nil, let image = library.selected?.image else {
                hover?.open(page: .capture, pinned: true)
                return
            }
            if settings.reducesMotion {
                hover?.open(page: .capture, pinned: true)
            } else {
                // The thumbnail flies into the notch; the preview opens as it lands.
                captureFlight.play(image, geometry: state.geometry, fromFullScreen: mode == .single(.screen)) { [weak self] in
                    self?.hover?.open(page: .capture, pinned: true)
                }
            }
        }
    }

    /// A copy goes to the screenshots folder; the capture stays in the notch.
    func saveCapture(_ item: Capture) {
        guard library.save(item) != nil else { return }
        hover?.close()
        state.show(.captureSaved, for: .seconds(2))
    }

    /// Copied, ready to paste; the capture stays in the notch.
    func copyCapture(_ item: Capture) {
        library.copy(item)
        hover?.close()
        state.show(.captureCopied, for: .seconds(1.6))
    }

    func annotate(_ item: Capture) {
        hover?.close()
        annotation.open(item)
    }

    /// Start, then fold the panel: the countdown carries on as the notch's live activity.
    func startTimer(_ duration: TimeInterval) {
        timer.start(duration)
        hover?.close()
    }

    func openFinder() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
        hover?.close()
    }

    func openScreenshotsFolder() {
        capture.openScreenshotsFolder()
        hover?.close()
    }
}
