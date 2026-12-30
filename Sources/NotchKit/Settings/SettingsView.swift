import AppKit
import CoreBluetooth
import ServiceManagement
import SwiftUI

final class SettingsWindowController {
    private var window: NSWindow?

    func show(settings: AppSettings, capture: CaptureService) {
        if window == nil {
            let view = SettingsView().environment(settings).environment(capture)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Réglages"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Native settings in the System Settings idiom: identity, then a few short
/// groups of real choices. No explanatory panels.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(CaptureService.self) private var capture
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            header
            Form {
                Section {
                    Toggle("Ouvrir au survol", isOn: $settings.hoverToOpen)
                    if settings.hoverToOpen {
                        LabeledContent("Fermeture après") {
                            HStack(spacing: 10) {
                                Slider(value: closeDelay, in: 0.15...0.6)
                                    .labelsHidden()
                                    .frame(width: 140)
                                Text("\(Int((settings.closeDelay * 1000).rounded())) ms")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(width: 50, alignment: .trailing)
                            }
                        }
                    }
                    Picker("Raccourci", selection: $settings.hotKey) {
                        ForEach(HotKeyPreset.allCases) { Text($0.title).tag($0) }
                    }
                    if settings.hotKeyUnavailable {
                        Text("Ce raccourci est déjà utilisé par une autre app.")
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                    Toggle("Ouvrir à la connexion", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, enabled in updateLoginItem(enabled) }
                    if let loginError {
                        Text(loginError).font(.callout).foregroundStyle(.red)
                    }
                }

                Section("Affichage") {
                    Toggle("Activités sur l’encoche fermée", isOn: $settings.showsLiveActivities)
                    Toggle("Animation de connexion Bluetooth", isOn: $settings.connectionRipple)
                    Picker("Animations", selection: $settings.motion) {
                        Text("Système").tag(MotionPreference.system)
                        Text("Standard").tag(MotionPreference.standard)
                        Text("Réduites").tag(MotionPreference.reduced)
                    }
                    .pickerStyle(.segmented)
                    Picker("Écran", selection: $settings.screen) {
                        Text("Intégré").tag(ScreenPreference.builtIn)
                        Text("Principal").tag(ScreenPreference.main)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Modules") {
                    ModuleToggle(title: "Fichiers", symbol: "tray", isOn: $settings.showsShelf)
                    ModuleToggle(title: "Vidéo", symbol: "video", isOn: $settings.showsVideo)
                    ModuleToggle(title: "Capture", symbol: "camera.viewfinder", isOn: $settings.showsCapture)
                    ModuleToggle(title: "Utilitaires", symbol: "slider.horizontal.3", isOn: $settings.showsUtilities)
                }

                Section("Autorisations") {
                    PermissionRow(title: "Enregistrement de l’écran", granted: capture.hasPermission) {
                        capture.requestPermission()
                    }
                    PermissionRow(title: "Bluetooth", granted: CBManager.authorization == .allowedAlways) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)

            HStack {
                Spacer()
                Button("Quitter NotchOS") { NSApp.terminate(nil) }
                    .buttonStyle(.link)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { capture.refreshPermission() }
    }

    /// Continuous slider, value kept on 10 ms steps.
    private var closeDelay: Binding<Double> {
        Binding(get: { settings.closeDelay }, set: { settings.closeDelay = ($0 * 100).rounded() / 100 })
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
            Text("NotchOS Mini")
                .font(.title3.weight(.semibold))
        }
        .padding(.top, 34)
        .padding(.bottom, 2)
    }

    private func updateLoginItem(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Impossible de modifier l’ouverture à la connexion."
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct ModuleToggle: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        LabeledContent(title) {
            if granted {
                Label("Autorisé", systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
            } else {
                Button("Autoriser…", action: action)
            }
        }
    }
}
