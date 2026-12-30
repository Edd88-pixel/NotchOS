import AppKit
import Observation
import OSLog
import ScreenCaptureKit

/// Screenshots: full screen through ScreenCaptureKit (NotchOS excluded from the
/// image), area and window through the system selector of /usr/sbin/screencapture.
@Observable
final class CaptureService {
    enum Mode: CaseIterable, Identifiable {
        case area, window, screen
        var id: Self { self }

        var title: String {
            switch self {
            case .area: "Zone"
            case .window: "Fenêtre"
            case .screen: "Écran"
            }
        }

        var symbol: String {
            switch self {
            case .area: "rectangle.dashed"
            case .window: "macwindow"
            case .screen: "menubar.dock.rectangle"
            }
        }
    }

    enum Shot: Equatable {
        case single(Mode)
        case page
    }

    private(set) var hasPermission = CGPreflightScreenCaptureAccess()
    private(set) var lastError: String?
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "Capture")

    func refreshPermission() {
        hasPermission = CGPreflightScreenCaptureAccess()
    }

    /// Shows the system prompt the first time, then sends to System Settings.
    func requestPermission() {
        if !CGRequestScreenCaptureAccess() {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
        refreshPermission()
    }

    /// The captured file, or nil when the user cancelled the selection.
    func capture(_ mode: Shot, on screen: NSScreen) async -> URL? {
        lastError = nil
        let url = Self.temporaryURL()
        do {
            switch mode {
            case .page: try await ScrollingCapture().capture(on: screen, to: url)
            case .single(.screen): try await captureScreen(screen, to: url)
            case .single(.area): try await runSystemCapture(["-i", "-s", url.path])
            case .single(.window): try await runSystemCapture(["-i", "-w", url.path])
            }
        } catch is CancellationError {
            return nil
        } catch {
            log.error("Capture failed: \(error.localizedDescription, privacy: .public)")
            lastError = (error as? LocalizedError)?.errorDescription ?? "La capture a échoué."
            return nil
        }
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func openScreenshotsFolder() {
        NSWorkspace.shared.open(CaptureLibrary.screenshotsFolder())
    }

    // MARK: Capture back ends

    private func captureScreen(_ screen: NSScreen, to url: URL) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.width = Int(CGFloat(display.width) * screen.backingScaleFactor)
        configuration.height = Int(CGFloat(display.height) * screen.backingScaleFactor)
        configuration.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard let data = PNGEncoding.data(image, dpi: 72 * screen.backingScaleFactor) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url)
        NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif", byReference: true)?.play()
    }

    private func runSystemCapture(_ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = arguments
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    // MARK: Files

    private static func temporaryURL() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchOS Captures", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(fileName())
    }

    private static func fileName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "yyyy-MM-dd 'à' HH.mm.ss"
        return "Capture d’écran \(formatter.string(from: .now)).png"
    }
}
