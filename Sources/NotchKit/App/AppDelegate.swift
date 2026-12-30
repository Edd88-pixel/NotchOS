import AppKit
import OSLog
import ServiceManagement
import SwiftUI

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let services = NotchServices()
    private var settings: AppSettings { services.settings }

    private var state: NotchState!
    private var window: NotchWindow!
    private var hover: HoverCoordinator!
    private var actions: NotchActions!
    private var hotKey: GlobalHotKey?
    private let settingsWindow = SettingsWindowController()
    private let ripple = RippleOverlay()
    /// Last wave per device: reconnections (wake from sleep…) only show the banner.
    private var lastRipple: [String: Date] = [:]

    override public init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // scripts/install.sh passes this once, so the installed copy opens at login.
        if CommandLine.arguments.contains("--register-login-item") {
            do {
                try SMAppService.mainApp.register()
            } catch {
                Logger(subsystem: "com.eddy.NotchOS", category: "Install")
                    .error("Login item registration failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        state = NotchState(geometry: NotchGeometry(screen: targetScreen()), settings: settings,
                           music: services.music, timer: services.timer)
        window = NotchWindow(frame: state.geometry.windowFrame)
        hover = HoverCoordinator(state: state, settings: settings, window: window)
        actions = NotchActions(hover: hover, state: state, capture: services.capture, library: services.captures,
                               timer: services.timer,
                               settings: settings) { [weak self] in
            self?.showSettings()
        }
        window.contentView = NotchHostingView(rootView: services.inject(NotchRootView(), state: state, actions: actions))
        window.orderFrontRegardless()

        services.battery.onEvent = { [weak self] activity in self?.state.show(activity) }
        // Stays until you look at it (hover, click or shortcut opens the panel), at most 30 s.
        services.timer.onFinish = { [weak self] in self?.state.show(.timerFinished, for: .seconds(30)) }
        services.bluetooth.onConnect = { [weak self] device in self?.deviceConnected(device) }
        services.bluetooth.onDisconnect = { [weak self] device in
            self?.state.show(.device(device, connected: false), for: .seconds(2.5))
        }
        services.start()
        hover.start()
        hover.fitWindowToSurface()
        observeSurface()

        hotKey = GlobalHotKey { [weak self] in self?.hover.toggle() }
        observeSettings()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.relocate() }
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        services.music.stop()
    }

    /// Reopening the app from Finder or Spotlight shows the settings: the only
    /// visible way back to them for an app without a Dock icon.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    /// AirDrop-like moment: the light wave leaves the notch while it grows into the banner.
    private func deviceConnected(_ device: BluetoothDeviceInfo) {
        state.show(.device(device, connected: true), for: .seconds(3.5))
        let recentlyPlayed = lastRipple[device.name].map { Date.now.timeIntervalSince($0) < 600 } ?? false
        guard settings.connectionRipple, !recentlyPlayed, !state.isOpen, !settings.reducesMotion else { return }
        lastRipple[device.name] = .now
        ripple.play(geometry: state.geometry)
    }

    private func showSettings() {
        settingsWindow.show(settings: settings, capture: services.capture)
    }

    private func targetScreen() -> NSScreen {
        let notched = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
        switch settings.screen {
        case .builtIn: return notched ?? NSScreen.main ?? NSScreen.screens[0]
        case .main: return NSScreen.main ?? NSScreen.screens[0]
        }
    }

    private func relocate() {
        let geometry = NotchGeometry(screen: targetScreen())
        guard geometry != state.geometry else { return }
        hover.close()
        state.geometry = geometry
        hover.prepareWindowForChange()
    }

    /// Compact activities come and go with the services (music, timer, battery):
    /// give the window room before they animate.
    private func observeSurface() {
        withObservationTracking {
            _ = state.compactContent
        } onChange: { [weak self] in
            // Runs before the change is applied, on the main thread that makes it:
            // the window is already large when the wings start to grow.
            MainActor.assumeIsolated { self?.hover.prepareWindowForChange() }
            Task { @MainActor in self?.observeSurface() }
        }
    }

    /// Re-applies the settings that live outside SwiftUI whenever they change.
    private func observeSettings() {
        withObservationTracking {
            settings.hotKeyUnavailable = !(hotKey?.register(settings.hotKey) ?? true)
            _ = settings.screen
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.relocate()
                self?.observeSettings()
            }
        }
    }
}
