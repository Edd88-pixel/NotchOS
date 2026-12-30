import AppKit
import ScreenCaptureKit
import SwiftUI

enum ScrollFailure: LocalizedError {
    case permission, target, overlap, stationary

    var errorDescription: String? {
        switch self {
        case .permission: "Autorisez NotchOS dans Accessibilité."
        case .target: "Fenêtre indisponible."
        case .overlap: "Raccord impossible."
        case .stationary: "Aucun défilement."
        }
    }
}

final class ScrollingCapture {
    private var cancelled = false
    private let stitcher = PageStitcher()

    func capture(on screen: NSScreen, to url: URL) async throws {
        guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
            throw ScrollFailure.permission
        }
        guard let source = try await VideoSource.select(.area, frame: screen.frame),
              let crop = source.crop else { throw CancellationError() }
        let config = SCStreamConfiguration()
        let scale = CGFloat(source.filter.pointPixelScale)
        config.sourceRect = crop
        config.width = Int(crop.width * scale)
        config.height = Int(crop.height * scale)
        config.showsCursor = false
        guard config.width >= 96, config.height >= 160 else { throw PageError.small }
        let point = CGPoint(x: screen.frame.minX + crop.midX,
                            y: NSScreen.screens[0].frame.maxY - screen.frame.maxY + crop.midY)
        guard let window = windowID(at: point) else { throw ScrollFailure.target }
        let panel = progress(on: screen, avoiding: point)
        defer { panel.orderOut(nil) }
        // Let smooth scrolling and transient macOS scroll bars settle before each frame.
        try scroll(100_000, at: point, window: window)
        try await Task.sleep(for: .milliseconds(1250))
        var lastHeight = 0
        var stationary = 0
        var missed = 0
        let deadline = ContinuousClock.now + .seconds(240)
        while stationary < 2 {
            guard ContinuousClock.now < deadline else { throw PageError.limit }
            try checkTarget(point, window)
            let image = try await SCScreenshotManager.captureImage(contentFilter: source.filter, configuration: config)
            guard let height = try await stitcher.append(image) else {
                missed += 1
                guard missed < 3 else { throw ScrollFailure.overlap }
                try await Task.sleep(for: .milliseconds(350))
                continue
            }
            missed = 0
            stationary = height == lastHeight ? stationary + 1 : 0
            lastHeight = height
            if stationary < 2 {
                try scroll(-Int32(crop.height * 0.30), at: point, window: window)
                try await Task.sleep(for: .milliseconds(1250))
            }
        }
        try checkTarget(point, window)
        guard lastHeight > config.height else { throw ScrollFailure.stationary }
        panel.orderOut(nil)
        try await stitcher.save(to: url, dpi: 72 * scale)
    }

    private func checkTarget(_ point: CGPoint, _ window: CGWindowID) throws {
        if cancelled || Task.isCancelled { throw CancellationError() }
        guard windowID(at: point) == window else { throw ScrollFailure.target }
    }

    private func scroll(_ pixels: Int32, at point: CGPoint, window: CGWindowID) throws {
        try checkTarget(point, window)
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                  wheel1: pixels, wheel2: 0, wheel3: 0) else { throw ScrollFailure.target }
        event.location = point
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    private func windowID(at point: CGPoint) -> CGWindowID? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                 kCGNullWindowID) as? [[String: Any]]
        for item in windows ?? [] {
            guard item[kCGWindowOwnerPID as String] as? Int32 != ProcessInfo.processInfo.processIdentifier,
                  let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.contains(point) else { continue }
            return item[kCGWindowNumber as String] as? CGWindowID
        }
        return nil
    }

    private func progress(on screen: NSScreen, avoiding point: CGPoint) -> NSPanel {
        let nearBottom = NSScreen.screens[0].frame.maxY - point.y < screen.visibleFrame.minY + 82
        let y = nearBottom ? screen.visibleFrame.maxY - 100 : screen.visibleFrame.minY + 26
        let frame = CGRect(x: screen.visibleFrame.midX - 139, y: y, width: 278, height: 44)
        let panel = NSPanel(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView:
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text("Capture en cours").font(.system(size: 13, weight: .medium))
                PillButton(title: "Annuler", symbol: "xmark") { [weak self] in self?.cancelled = true }
            }
            .frame(width: 278, height: 44)
            .background(.black, in: Capsule())
            .environment(\.colorScheme, .dark)
        )
        panel.orderFrontRegardless()
        return panel
    }
}
