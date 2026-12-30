import SwiftUI

/// System output volume: mute toggle and a short slider. Shared by the music
/// and utilities pages.
struct VolumeControl: View {
    var sliderWidth: CGFloat = 84
    @Environment(VolumeController.self) private var volume

    var body: some View {
        HStack(spacing: 6) {
            Button { volume.setMuted(!volume.isMuted) } label: {
                Image(systemName: volume.isMuted || volume.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .help(volume.isMuted ? "Réactiver le son" : "Couper le son")
            .accessibilityLabel(volume.isMuted ? "Réactiver le son" : "Couper le son")
            CapsuleSlider(
                value: volume.isMuted ? 0 : Double(volume.volume),
                onScrub: { volume.setVolume(Float($0)) },
                onCommit: { volume.setVolume(Float($0)) },
                label: "Volume"
            )
            .frame(width: sliderWidth)
        }
        .disabled(!volume.isAdjustable)
        .opacity(volume.isAdjustable ? 1 : 0.4)
        .help(volume.isAdjustable ? "" : "Le volume de cette sortie audio n’est pas réglable")
    }
}
