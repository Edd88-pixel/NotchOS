import AVFoundation
import SwiftUI

struct VideoPreview: View {
    let clip: VideoClip
    @Environment(NotchState.self) private var state
    @State private var thumbnail: CGImage?
    @State private var duration: String?
    @State private var previewFailed = false

    var body: some View {
        Button {
            state.video.open(clip.url)
        } label: {
            ZStack {
                Color.white.opacity(0.09)
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 2)
                        .resizable()
                        .scaledToFill()
                } else if previewFailed {
                    Image(systemName: "film")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(10)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(10)
                }
            }
            .frame(width: 196, height: 112)
            .overlay {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, 2)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.72), in: Circle())
            }
            .overlay(alignment: .bottomTrailing) {
                if let duration {
                    Text(duration)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 4))
                        .padding(5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.16)))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("Ouvrir la vidéo")
        .accessibilityValue(duration ?? "")
        .help(previewFailed ? "Aperçu indisponible" : "Ouvrir ou glisser la vidéo vers une autre app")
        .task {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: clip.url))
            generator.maximumSize = CGSize(width: 588, height: 336)
            generator.appliesPreferredTrackTransform = true
            do {
                duration = TimeFormat.clock(try await clip.duration().rounded(.up))
                thumbnail = try await generator.image(at: .zero).image
            } catch {
                if !Task.isCancelled { previewFailed = true }
            }
        }
    }
}
