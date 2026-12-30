import AppKit
import Observation
import OSLog

/// An app that recently played audio, with what it was playing.
struct MediaSource: Identifiable, Equatable {
    let bundleID: String
    let name: String
    let icon: NSImage
    var lastTitle: String

    var id: String { bundleID }

    /// Spotify or Music, open right now: the only sources we can really resume.
    var canResume: Bool {
        MediaSourceHistory.scriptablePlayers.contains(bundleID)
            && !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
}

/// The last apps that played audio, so you can go back to Spotify after a
/// video in the browser in one click. Kept across launches.
@Observable
final class MediaSourceHistory {
    private(set) var sources: [MediaSource] = []

    static let scriptablePlayers: Set<String> = ["com.spotify.client", "com.apple.Music"]
    private static let limit = 4

    @ObservationIgnored private let defaults: UserDefaults
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "MediaSources")

    init(defaults: UserDefaults = .standard,
         runningApps: [String] = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) {
        self.defaults = defaults
        let stored = defaults.array(forKey: Key.sources) as? [[String: String]] ?? []
        sources = stored.compactMap { entry in
            guard let id = entry["id"] else { return nil }
            return Self.source(for: id, title: entry["title"] ?? "")
        }
        // Spotify or Music already open can be resumed right away, even before
        // NotchOS has seen them play.
        for id in Self.scriptablePlayers.sorted() where runningApps.contains(id) && !sources.contains(where: { $0.bundleID == id }) {
            if let source = Self.source(for: id, title: "") { sources.append(source) }
        }
    }

    /// Records the app now playing; it moves to the front of the list.
    func record(bundleID: String?, title: String) {
        guard let bundleID else { return }
        if sources.first?.bundleID == bundleID {
            if sources[0].lastTitle != title { sources[0].lastTitle = title; save() }
            return
        }
        guard let source = Self.source(for: bundleID, title: title) else { return }
        sources.removeAll { $0.bundleID == bundleID }
        sources.insert(source, at: 0)
        sources = Array(sources.prefix(Self.limit))
        save()
    }

    /// Recent apps other than the one playing now.
    func others(than bundleID: String?) -> [MediaSource] {
        Array(sources.filter { $0.bundleID != bundleID }.prefix(2))
    }

    /// The source refused to play (Automation denied, nothing queued…).
    private(set) var failedResume: MediaSource?

    /// Spotify and Music resume playing; any other app is brought to the front.
    /// `completion(false)` reports a refused resume so the caller can undo its pause.
    func resume(_ source: MediaSource, completion: @escaping @MainActor @Sendable (Bool) -> Void = { _ in }) {
        failedResume = nil
        guard source.canResume else {
            activate(source)
            completion(true)
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "tell application id \"\(source.bundleID)\" to play"]
        process.terminationHandler = { [weak self, log] proc in
            let succeeded = proc.terminationStatus == 0
            if !succeeded {
                log.error("Resume failed for \(source.bundleID, privacy: .public) (status \(proc.terminationStatus))")
            }
            Task { @MainActor in
                if !succeeded { self?.failedResume = source }
                completion(succeeded)
            }
        }
        do {
            try process.run()
        } catch {
            log.error("Cannot run osascript: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Réglages Système › Confidentialité › Automatisation.
    func openAutomationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
        NSWorkspace.shared.open(url)
    }

    private func activate(_ source: MediaSource) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func save() {
        defaults.set(sources.map { ["id": $0.bundleID, "title": $0.lastTitle] }, forKey: Key.sources)
    }

    private static func source(for bundleID: String, title: String) -> MediaSource? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return MediaSource(bundleID: bundleID, name: name, icon: NSWorkspace.shared.icon(forFile: url.path), lastTitle: title)
    }

    private enum Key {
        static let sources = "media.recentSources"
    }
}
