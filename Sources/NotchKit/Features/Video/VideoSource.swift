import AppKit
@preconcurrency import ScreenCaptureKit

struct VideoSource {
    let filter: SCContentFilter
    var crop: CGRect?

    static func select(_ mode: CaptureService.Mode, frame: CGRect) async throws -> VideoSource? {
        if mode == .window {
            guard let filter = try await WindowPicker().select() else { return nil }
            return VideoSource(filter: filter)
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame == frame }),
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { throw VideoError.screenMissing }

        var crop: CGRect?
        if mode == .area {
            guard let rect = await AreaSelection.select(on: screen) else { return nil }
            crop = rect
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == id }),
              screen.frame == frame else { throw VideoError.screenMissing }
        let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        return VideoSource(filter: filter, crop: crop)
    }

    func configuration() throws -> SCStreamConfiguration {
        let size = try Self.pixelSize((crop ?? filter.contentRect).size, scale: CGFloat(filter.pointPixelScale))
        let config = SCStreamConfiguration()
        config.width = Int(size.width)
        config.height = Int(size.height)
        if let crop { config.sourceRect = crop }
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.showsCursor = true
        config.showMouseClicks = true
        config.capturesAudio = false
        return config
    }

    // Keep the aspect ratio, with even H.264 dimensions and a 2560-pixel longest side.
    static func pixelSize(_ size: CGSize, scale: CGFloat) throws -> CGSize {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              scale.isFinite, scale > 0 else { throw VideoError.invalidSize }
        let ratio = min(scale, 2560 / max(size.width, size.height))
        let result = CGSize(width: floor(size.width * ratio / 2) * 2, height: floor(size.height * ratio / 2) * 2)
        guard min(result.width, result.height) >= 16 else { throw VideoError.invalidSize }
        return result
    }
}

enum VideoError: LocalizedError {
    case screenMissing, invalidSize

    var errorDescription: String? {
        switch self {
        case .screenMissing: "Écran indisponible."
        case .invalidSize: "Sélectionnez une zone ou une fenêtre plus grande."
        }
    }
}

private final class WindowPicker: NSObject, SCContentSharingPickerObserver {
    private var pending: CheckedContinuation<SCContentFilter?, Error>?

    func select() async throws -> SCContentFilter? {
        let picker = SCContentSharingPicker.shared
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = .singleWindow
        config.allowsChangingSelectedContent = false
        if let id = Bundle.main.bundleIdentifier { config.excludedBundleIDs = [id] }
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        defer {
            picker.remove(self)
            picker.isActive = false
            pending = nil
        }
        return try await withCheckedThrowingContinuation {
            pending = $0
            picker.present(using: .window)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in self.complete(.success(nil)) }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                                          for stream: SCStream?) {
        Task { @MainActor in self.complete(.success(filter)) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in self.complete(.failure(error)) }
    }

    private func complete(_ result: sending Result<SCContentFilter?, Error>) {
        pending?.resume(with: result)
        pending = nil
    }
}
