import AppKit
import Observation

/// A single countdown. It stores an end date rather than ticking, so nothing
/// runs while the time passes; views read the remaining time when they draw.
@Observable
final class QuickTimer {
    enum State: Equatable {
        case idle
        case running(endsAt: Date)
        case paused(remaining: TimeInterval)
    }

    private(set) var state: State = .idle
    private(set) var duration: TimeInterval = 0
    /// Duration selected on the slider: the last one chosen.
    var draft: TimeInterval { didSet { defaults.set(draft, forKey: Key.draft) } }
    private let defaults: UserDefaults
    /// Called on the main actor when the countdown reaches zero.
    var onFinish: (() -> Void)?
    private var finishTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let draft = defaults.double(forKey: Key.draft)
        self.draft = draft > 0 ? draft : 15 * 60
    }

    var isRunning: Bool { if case .running = state { true } else { false } }

    /// End time of a running countdown, for the "rings at" line.
    var endDate: Date? { if case let .running(endsAt) = state { endsAt } else { nil } }


    var isActive: Bool { state != .idle }

    func remaining(at date: Date = .now) -> TimeInterval {
        switch state {
        case .idle: 0
        case let .running(endsAt): max(endsAt.timeIntervalSince(date), 0)
        case let .paused(remaining): remaining
        }
    }

    func start(_ seconds: TimeInterval) {
        guard seconds >= 1 else { return }
        duration = seconds
        run(for: seconds)
    }

    func pause() {
        guard case .running = state else { return }
        finishTask?.cancel()
        state = .paused(remaining: remaining())
    }

    func resume() {
        guard case let .paused(remaining) = state else { return }
        run(for: remaining)
    }

    func stop() {
        finishTask?.cancel()
        state = .idle
    }

    private enum Key {
        static let draft = "timer.draft"
    }

    private func run(for interval: TimeInterval) {
        finishTask?.cancel()
        state = .running(endsAt: .now.addingTimeInterval(interval))
        finishTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(interval))
            guard !Task.isCancelled, let self else { return }
            self.state = .idle
            NSSound(named: "Glass")?.play()
            self.onFinish?()
        }
    }
}

nonisolated enum TimeFormat {
    /// 0:42, 4:05, 1:02:10 — the style used by macOS media controls.
    static func clock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    /// 5 min, 1 h 30, 45 s — labels for timer presets.
    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) h") }
        if minutes > 0 { parts.append(hours > 0 ? String(format: "%02d", minutes) : "\(minutes) min") }
        if secs > 0 { parts.append("\(secs) s") }
        return parts.isEmpty ? "0 s" : parts.joined(separator: " ")
    }
}
