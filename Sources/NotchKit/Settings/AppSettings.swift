import AppKit
import Observation

enum MotionPreference: String, CaseIterable, Identifiable {
    case system, standard, reduced
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Selon les réglages système"
        case .standard: "Standard"
        case .reduced: "Réduites"
        }
    }
}

enum ScreenPreference: String, CaseIterable, Identifiable {
    case builtIn, main
    var id: String { rawValue }

    var title: String {
        switch self {
        case .builtIn: "Écran intégré"
        case .main: "Écran principal"
        }
    }
}

/// User preferences, persisted in UserDefaults as soon as they change.
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var hoverToOpen: Bool { didSet { defaults.set(hoverToOpen, forKey: Key.hoverToOpen) } }
    /// Delay before the panel closes once the pointer has left it, in seconds.
    var closeDelay: Double { didSet { defaults.set(closeDelay, forKey: Key.closeDelay) } }
    var motion: MotionPreference { didSet { defaults.set(motion.rawValue, forKey: Key.motion) } }
    var showsLiveActivities: Bool { didSet { defaults.set(showsLiveActivities, forKey: Key.liveActivities) } }
    var connectionRipple: Bool { didSet { defaults.set(connectionRipple, forKey: Key.connectionRipple) } }
    var screen: ScreenPreference { didSet { defaults.set(screen.rawValue, forKey: Key.screen) } }
    var hotKey: HotKeyPreset { didSet { defaults.set(hotKey.rawValue, forKey: Key.hotKey) } }
    var showsShelf: Bool { didSet { defaults.set(showsShelf, forKey: Key.shelf) } }
    var showsVideo: Bool { didSet { defaults.set(showsVideo, forKey: Key.video) } }
    var showsCapture: Bool { didSet { defaults.set(showsCapture, forKey: Key.capture) } }
    var showsUtilities: Bool { didSet { defaults.set(showsUtilities, forKey: Key.utilities) } }

    /// Mirrors System Settings › Accessibility › Reduce motion, updated live.
    private(set) var systemReducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    /// The global shortcut could not be registered (another app owns it).
    var hotKeyUnavailable = false
    @ObservationIgnored private var accessibilityObserver: NSObjectProtocol?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.hoverToOpen: true,
            Key.closeDelay: 0.28,
            Key.motion: MotionPreference.system.rawValue,
            Key.liveActivities: true,
            Key.connectionRipple: true,
            Key.screen: ScreenPreference.builtIn.rawValue,
            Key.hotKey: HotKeyPreset.controlOptionN.rawValue,
            Key.shelf: true,
            Key.video: true,
            Key.capture: true,
            Key.utilities: true,
        ])
        hoverToOpen = defaults.bool(forKey: Key.hoverToOpen)
        closeDelay = defaults.double(forKey: Key.closeDelay)
        motion = MotionPreference(rawValue: defaults.string(forKey: Key.motion) ?? "") ?? .system
        showsLiveActivities = defaults.bool(forKey: Key.liveActivities)
        connectionRipple = defaults.bool(forKey: Key.connectionRipple)
        screen = ScreenPreference(rawValue: defaults.string(forKey: Key.screen) ?? "") ?? .builtIn
        hotKey = HotKeyPreset(rawValue: defaults.string(forKey: Key.hotKey) ?? "") ?? .none
        showsShelf = defaults.bool(forKey: Key.shelf)
        showsVideo = defaults.bool(forKey: Key.video)
        showsCapture = defaults.bool(forKey: Key.capture)
        showsUtilities = defaults.bool(forKey: Key.utilities)
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.systemReducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }
        }
    }

    var reducesMotion: Bool {
        switch motion {
        case .system: systemReducesMotion
        case .standard: false
        case .reduced: true
        }
    }

    private enum Key {
        static let hoverToOpen = "hoverToOpen"
        static let closeDelay = "closeDelay"
        static let motion = "motion"
        static let liveActivities = "liveActivities"
        static let connectionRipple = "connectionRipple"
        static let screen = "screen"
        static let hotKey = "hotKey"
        static let shelf = "module.shelf"
        static let video = "module.video"
        static let capture = "module.capture"
        static let utilities = "module.utilities"
    }
}
