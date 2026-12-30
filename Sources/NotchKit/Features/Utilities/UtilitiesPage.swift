import SwiftUI

/// The timer centred under the notch; battery and shortcuts on a slim line below.
struct UtilitiesPage: View {
    var body: some View {
        VStack(spacing: 0) {
            TimerPanel()
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 10)
            SystemRow()
        }
    }
}

private struct SystemRow: View {
    @Environment(BatteryMonitor.self) private var battery
    @Environment(NotchActions.self) private var actions

    var body: some View {
        HStack(spacing: 8) {
            if battery.hasBattery {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(tint)
                    Text("\(battery.level) %")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(status)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer()
            PillButton(title: "Finder", symbol: "folder", action: actions.openFinder)
            // The macOS screenshots folder by its real name (usually "Bureau"), not to be
            // confused with the captures kept in the notch.
            PillButton(title: screenshotsFolderName, symbol: "photo.on.rectangle", action: actions.openScreenshotsFolder)
        }
    }

    private var symbol: String {
        if battery.isCharging { return "battery.100percent.bolt" }
        switch battery.level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var tint: Color {
        if battery.isCharging { return Color(nsColor: .systemGreen) }
        if battery.level <= 20 { return Color(nsColor: .systemRed) }
        if battery.isLowPowerMode { return Color(nsColor: .systemYellow) }
        return .primary
    }

    private var screenshotsFolderName: String {
        let folder = CaptureLibrary.screenshotsFolder()
        return (try? folder.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? folder.lastPathComponent
    }

    private var status: String {
        if battery.isCharging { return "En charge" }
        if battery.isPluggedIn { return "Branché" }
        return battery.isLowPowerMode ? "Économie d’énergie" : "Sur batterie"
    }
}
