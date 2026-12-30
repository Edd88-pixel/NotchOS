import AppKit
import Observation
import OSLog

nonisolated struct NowPlayingTrack: Equatable, Sendable {
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var elapsed: TimeInterval
    var timestamp: Date
    var rate: Double
    var sourceBundleID: String?

    /// Identity of the song, used to drive the track-change transition.
    var key: String { "\(title)|\(artist)|\(album)" }

    func position(at date: Date, playing: Bool) -> TimeInterval {
        var position = elapsed
        if playing { position += date.timeIntervalSince(timestamp) * max(rate, 0) }
        return duration > 0 ? min(max(position, 0), duration) : max(position, 0)
    }
}

/// Now Playing for every app that publishes it to macOS (Spotify, Music,
/// Safari, Chrome, YouTube Music…). The data comes from a helper running in
/// /usr/bin/perl — see Helpers/NowPlayingBridge — streaming one JSON line per change.
@Observable
final class NowPlayingService {
    enum Availability: Equatable {
        case starting, running, unavailable
    }

    private(set) var track: NowPlayingTrack?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    /// Tint sampled from the artwork, kept bright and away from violet hues.
    private(set) var artworkTint: ArtworkTint.RGB = .white
    private(set) var availability: Availability = .starting
    private(set) var sourceName: String?
    private(set) var sourceIcon: NSImage?
    /// Apps that played audio recently, to switch back in one click.
    let history = MediaSourceHistory()

    private let scriptURL: URL?
    private let bridgeURL: URL?
    private var process: Process?
    private var input: FileHandle?
    private var readTask: Task<Void, Never>?
    private var failures = 0
    private var toggleCheck: Task<Void, Never>?
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "NowPlaying")

    init(resources: Bundle = .main) {
        scriptURL = resources.url(forResource: "now-playing", withExtension: "pl")
        bridgeURL = resources.url(forResource: "NowPlayingBridge", withExtension: "dylib")
    }

    func start() {
        guard process == nil, let script = scriptURL, let bridge = bridgeURL else {
            log.error("Now Playing helper missing from the bundle")
            availability = .unavailable
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, bridge.path]
        let output = Pipe()
        let input = Pipe()
        process.standardOutput = output
        process.standardInput = input
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] proc in
            let status = proc.terminationStatus
            Task { @MainActor in self?.helperDidExit(status: status) }
        }

        do {
            try process.run()
        } catch {
            log.error("Cannot launch Now Playing helper: \(error.localizedDescription, privacy: .public)")
            availability = .unavailable
            return
        }
        self.process = process
        self.input = input.fileHandleForWriting
        consume(output.fileHandleForReading)
    }

    func stop() {
        readTask?.cancel()
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
    }

    // MARK: Commands

    func togglePlayPause() {
        // Reflect the change immediately; macOS confirms it with an update,
        // otherwise the previous state comes back.
        let previous = isPlaying
        isPlaying.toggle()
        send("send 2")
        toggleCheck?.cancel()
        toggleCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled, let self else { return }
            self.isPlaying = previous
        }
    }

    func nextTrack() { send("send 4") }
    func previousTrack() { send("send 5") }

    func seek(to seconds: TimeInterval) {
        guard var current = track else { return }
        current.elapsed = seconds
        current.timestamp = .now
        track = current
        send("seek \(seconds)")
    }

    /// Back to another app: what plays now pauses, then Spotify or Music resumes
    /// (other apps are brought to the front).
    func switchTo(_ source: MediaSource) {
        let pausedCurrent = source.canResume && isPlaying
        if pausedCurrent { send("send 1") }
        history.resume(source) { [weak self] succeeded in
            // Never leave silence behind: if the other app refused, the current one plays again.
            if !succeeded, pausedCurrent { self?.send("send 0") }
        }
    }

    func openSource() {
        guard let id = track?.sourceBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func send(_ command: String) {
        guard let input else { return }
        try? input.write(contentsOf: Data((command + "\n").utf8))
    }

    // MARK: Updates

    private func consume(_ handle: FileHandle) {
        readTask = Task.detached { [weak self] in
            do {
                for try await line in handle.bytes.lines {
                    guard let update = NowPlayingUpdate(line: line) else { continue }
                    await self?.apply(update)
                }
            } catch {
                // The pipe closes when the helper exits; terminationHandler reports it.
            }
        }
    }

    func apply(_ update: NowPlayingUpdate) {
        toggleCheck?.cancel()
        availability = .running
        failures = 0
        switch update.content {
        case .empty:
            track = nil
            isPlaying = false
            artwork = nil
            sourceName = nil
            sourceIcon = nil
        case let .track(newTrack, playing):
            let sourceChanged = newTrack.sourceBundleID != track?.sourceBundleID
            track = newTrack
            isPlaying = playing
            if sourceChanged { resolveSource(newTrack.sourceBundleID) }
            history.record(bundleID: newTrack.sourceBundleID, title: newTrack.title)
        }
        switch update.artwork {
        case .unchanged: break
        case .none:
            artwork = nil
            artworkTint = .white
        case let .image(data, tint):
            artwork = NSImage(data: data)
            artworkTint = tint
        }
    }

    private func resolveSource(_ bundleID: String?) {
        guard let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            sourceName = nil
            sourceIcon = nil
            return
        }
        sourceName = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        sourceIcon = NSWorkspace.shared.icon(forFile: url.path)
    }

    private func helperDidExit(status: Int32) {
        process = nil
        input = nil
        failures += 1
        log.error("Now Playing helper exited with status \(status)")
        // A crash of the helper (e.g. mediaremoted restarting) is recoverable;
        // repeated failures mean the system refuses the bridge.
        guard failures < 4 else {
            availability = .unavailable
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            start()
        }
    }
}

/// One decoded line from the helper. Decoding (base64 artwork, tint sampling)
/// happens off the main actor.
nonisolated struct NowPlayingUpdate: Sendable {
    enum Content: Sendable {
        case empty
        case track(NowPlayingTrack, playing: Bool)
    }

    enum Artwork: Sendable {
        case unchanged
        case none
        case image(Data, tint: ArtworkTint.RGB)
    }

    let content: Content
    let artwork: Artwork

    init?(line: String) {
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["error"] == nil
        else { return nil }

        if json["empty"] as? Bool == true {
            content = .empty
            artwork = .none
            return
        }
        guard let title = json["title"] as? String else { return nil }
        let track = NowPlayingTrack(
            title: title,
            artist: json["artist"] as? String ?? "",
            album: json["album"] as? String ?? "",
            duration: json["duration"] as? Double ?? 0,
            elapsed: json["elapsed"] as? Double ?? 0,
            timestamp: Date(timeIntervalSince1970: json["timestamp"] as? Double ?? Date.now.timeIntervalSince1970),
            rate: json["rate"] as? Double ?? 0,
            sourceBundleID: json["parentBundle"] as? String ?? json["bundle"] as? String
        )
        content = .track(track, playing: json["playing"] as? Bool ?? false)

        if let encoded = json["artwork"] as? String {
            if let imageData = Data(base64Encoded: encoded), !imageData.isEmpty {
                artwork = .image(imageData, tint: ArtworkTint.sample(imageData))
            } else {
                artwork = .none
            }
        } else {
            artwork = .unchanged
        }
    }
}
