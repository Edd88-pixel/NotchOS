import SwiftUI
import Observation

enum NotchPage: String, CaseIterable, Identifiable {
    case music, shelf, video, capture, utilities

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: "Musique"
        case .shelf: "Fichiers"
        case .video: "Vidéo"
        case .capture: "Capture"
        case .utilities: "Utilitaires"
        }
    }

    var symbol: String {
        switch self {
        case .music: "music.note"
        case .shelf: "tray"
        case .video: "video"
        case .capture: "camera.viewfinder"
        case .utilities: "slider.horizontal.3"
        }
    }

    /// Height of the area below the notch row. Fixed per page so the surface
    /// animates between known sizes and hover zones never lag behind.
    var contentHeight: CGFloat {
        switch self {
        case .music: 146
        case .shelf: 120
        case .video: 156
        case .capture: 128
        case .utilities: 178
        }
    }
}

/// Short-lived information shown on the closed notch, iPhone-style.
enum TransientActivity: Equatable {
    case charging(level: Int)
    case lowBattery(level: Int)
    case timerFinished
    case captureSaved
    case captureCopied
    /// A Bluetooth device connected or disconnected: shown as a short banner.
    case device(BluetoothDeviceInfo, connected: Bool)

    var isBanner: Bool { if case .device = self { true } else { false } }
}

/// What the closed notch shows on its two wings.
enum CompactContent: Equatable {
    case music
    case timer
    case recording(Date)
    case transient(TransientActivity)

    /// Width added on each side of the hardware notch, the concave ear included.
    var wingWidth: CGFloat {
        switch self {
        case .music: 42
        case .timer: 60
        case .recording: 76
        case .transient(.timerFinished): 46
        case .transient(.captureSaved), .transient(.captureCopied): 92
        case .transient(.device): 72
        case .transient: 52
        }
    }
}

@Observable
final class NotchState {
    enum Presentation { case closed, open }

    private(set) var presentation: Presentation = .closed
    var page: NotchPage = .music
    /// A file drag is happening near the notch: the surface opens as a drop zone.
    private(set) var isReceivingDrag = false
    var isDropTargeted = false
    private(set) var transient: TransientActivity?
    var geometry: NotchGeometry
    /// Open state that survives the pointer leaving, e.g. after the hot key or a capture.
    private(set) var isPinned = false

    private let settings: AppSettings
    private let music: NowPlayingService
    let video = VideoRecorder()
    private let timer: QuickTimer
    private var transientTask: Task<Void, Never>?
    private var lastPage: NotchPage = .video

    init(geometry: NotchGeometry, settings: AppSettings, music: NowPlayingService, timer: QuickTimer) {
        self.geometry = geometry
        self.settings = settings
        self.music = music
        self.timer = timer
    }

    var isOpen: Bool { presentation == .open }

    var compactContent: CompactContent? {
        if case let .recording(start) = video.phase { return .recording(start) }
        if let transient { return .transient(transient) }
        guard settings.showsLiveActivities else { return nil }
        if timer.isRunning { return .timer }
        if music.isPlaying, music.track != nil { return .music }
        return nil
    }

    var surfaceSize: CGSize {
        let notch = geometry.notchSize
        if isOpen {
            return CGSize(width: NotchGeometry.openWidth, height: notch.height + page.contentHeight)
        }
        if let compactContent {
            let bannerHeight: CGFloat = transient?.isBanner == true ? 46 : 0
            return CGSize(width: notch.width + compactContent.wingWidth * 2, height: notch.height + bannerHeight)
        }
        // Tucked slightly inside the hardware notch so no corner peeks out.
        return geometry.hasHardwareNotch
            ? CGSize(width: notch.width - 6, height: notch.height - 2)
            : notch
    }

    var topRadius: CGFloat { isOpen ? NotchGeometry.earRadius : (isShowingBanner ? 10 : 6) }
    var bottomRadius: CGFloat { isOpen ? 24 : (isShowingBanner ? 22 : 12) }
    private var isShowingBanner: Bool { !isOpen && transient?.isBanner == true }

    var surfaceRect: CGRect { geometry.screenRect(for: surfaceSize) }

    var visiblePages: [NotchPage] {
        var pages: [NotchPage] = [.music]
        if settings.showsShelf { pages.append(.shelf) }
        if settings.showsVideo || video.phase != .idle { pages.append(.video) }
        if settings.showsCapture { pages.append(.capture) }
        if settings.showsUtilities { pages.append(.utilities) }
        return pages
    }

    // MARK: Transitions

    func open(page requested: NotchPage? = nil, pinned: Bool = false) {
        // Opening the notch is the acknowledgement of a finished timer.
        if transient == .timerFinished {
            transientTask?.cancel()
            transient = nil
        }
        if !isOpen {
            page = requested ?? defaultPage
        } else if let requested {
            page = requested
        }
        isPinned = pinned || isPinned
        presentation = .open
    }

    func close() {
        lastPage = page
        presentation = .closed
        isPinned = false
        isReceivingDrag = false
        isDropTargeted = false
    }

    /// Called once the pointer has been inside the surface: hover rules apply again.
    func unpin() { isPinned = false }

    func beginReceivingDrag() {
        isReceivingDrag = true
        open(page: .shelf)
    }

    func endReceivingDrag() { isReceivingDrag = false }

    func show(_ activity: TransientActivity, for duration: Duration = .seconds(3)) {
        transientTask?.cancel()
        transient = activity
        transientTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.transient = nil
        }
    }

    /// Music while something plays; otherwise the page you left last time.
    private var defaultPage: NotchPage {
        if video.phase != .idle { return .video }
        if music.isPlaying && music.track != nil { return .music }
        return visiblePages.contains(lastPage) ? lastPage : .music
    }
}
