import SwiftUI

/// Live activity on the closed notch: one element on each side of the hardware notch.
struct CompactNotch: View {
    let content: CompactContent
    let artworkSpace: Namespace.ID

    @Environment(NotchState.self) private var state
    @Environment(NowPlayingService.self) private var music
    @Environment(QuickTimer.self) private var timer
    @Environment(AppSettings.self) private var settings

    var body: some View {
        // The ear (top radius) eats into each wing: content is placed against the
        // visible black edge with the same gap as above and below it.
        let ear = state.topRadius
        let height = state.geometry.notchSize.height
        if case let .transient(.device(device, connected)) = content {
            DeviceBanner(device: device, connected: connected, notchHeight: height)
        } else {
            wings(ear: ear, height: height)
        }
    }

    private func wings(ear: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            leading
                .padding(.leading, ear + 8)
                .frame(width: content.wingWidth, alignment: .leading)
            Spacer(minLength: state.geometry.notchSize.width)
            trailing
                .padding(.trailing, ear + 8)
                .frame(width: content.wingWidth, alignment: .trailing)
        }
        .frame(height: height)
    }

    @ViewBuilder
    private var leading: some View {
        switch content {
        case .music:
            ArtworkView(image: music.artwork, size: 22, radius: 6)
                .matchedGeometryEffect(id: "artwork", in: artworkSpace)
                .id(music.track?.key)
                .transition(.opacity)
        case .recording:
            Image(systemName: "record.circle.fill")
                .foregroundStyle(Color(nsColor: .systemRed))
                .accessibilityLabel("Enregistrement vidéo en cours")
        case .timer:
            Image(systemName: "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemOrange))
        case let .transient(activity):
            Image(systemName: symbol(for: activity))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color(for: activity))
                .symbolEffect(.bounce, value: activity)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch content {
        case .music:
            PlaybackIndicator(
                isPlaying: music.isPlaying,
                tint: NSColor(music.artworkTint.color),
                reducedMotion: settings.reducesMotion
            )
        case let .recording(start):
            RecordingClock(start: start)
                .font(.system(size: 12, weight: .semibold))
        case .timer:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(TimeFormat.clock(timer.remaining(at: context.date).rounded(.up)))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color(nsColor: .systemOrange))
            }
        case let .transient(activity):
            Text(label(for: activity))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(color(for: activity))
        }
    }

    private func symbol(for activity: TransientActivity) -> String {
        switch activity {
        case .charging: "bolt.fill"
        case .lowBattery: "battery.25percent"
        case .timerFinished: "timer"
        case .captureSaved: "square.and.arrow.down"
        case .captureCopied: "doc.on.doc"
        case let .device(device, _): device.symbol
        }
    }

    private func label(for activity: TransientActivity) -> String {
        switch activity {
        case let .charging(level), let .lowBattery(level): "\(level) %"
        case .timerFinished: "0:00"
        case .captureSaved: "Enregistrée"
        case .captureCopied: "Copiée"
        case let .device(_, connected): connected ? "Connecté" : "Déconnecté"
        }
    }

    private func color(for activity: TransientActivity) -> Color {
        switch activity {
        case .charging: Color(nsColor: .systemGreen)
        case .lowBattery: Color(nsColor: .systemRed)
        case .timerFinished: Color(nsColor: .systemOrange)
        case .captureSaved, .captureCopied, .device: .white
        }
    }
}

/// Bluetooth banner: the notch grows downwards and shows the device under it.
private struct DeviceBanner: View {
    let device: BluetoothDeviceInfo
    let connected: Bool
    let notchHeight: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(connected ? "Connecté" : "Déconnecté")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(connected ? Color(nsColor: .systemGreen) : .secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.top, notchHeight)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
