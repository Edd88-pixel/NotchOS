import SwiftUI

struct VideoPage: View {
    @Environment(NotchState.self) private var state
    @Environment(NotchActions.self) private var actions
    @Environment(CaptureService.self) private var capture
    private var video: VideoRecorder { state.video }

    var body: some View {
        Group {
            switch video.phase {
            case .preparing:
                ProgressView("Préparation…")
            case .finishing:
                ProgressView("Enregistrement du fichier…")
            case let .recording(start):
                HStack(spacing: 14) {
                    Image(systemName: "record.circle.fill")
                        .foregroundStyle(Color(nsColor: .systemRed))
                        .accessibilityLabel("Enregistrement en cours")
                    RecordingClock(start: start)
                        .font(.system(size: 20, weight: .semibold))
                    PillButton(title: "Arrêter", symbol: "stop.fill", style: .primary) { video.stop() }
                }
            case .idle:
                idle
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            capture.refreshPermission()
            video.refreshLibrary()
        }
    }

    private var idle: some View {
        VStack(spacing: 6) {
            if !capture.hasPermission && video.clip == nil {
                PageMessage(symbol: "video", title: "Autorisez l’enregistrement de l’écran") {
                    PillButton(title: "Autoriser", symbol: "lock.open") { capture.requestPermission() }
                }
            } else if let clip = video.clip {
                VideoActions(clip: clip)
            } else {
                VStack(spacing: 18) {
                    videoTitle
                    recordingModes
                }
            }
            if let message = video.message {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(nsColor: .systemRed))
                    .lineLimit(video.clip == nil ? 2 : 1)
                    .help(message)
            }
        }
    }

    private var videoTitle: some View {
        Label {
            Text("Enregistrer une vidéo")
                .font(.system(size: 15, weight: .semibold))
        } icon: {
            Image(systemName: "video.fill")
                .foregroundStyle(Color(nsColor: .systemRed))
        }
        .accessibilityAddTraits(.isHeader)
    }

    private var recordingModes: some View {
        HStack(spacing: 8) {
            ForEach(CaptureService.Mode.allCases) { mode in
                PillButton(title: mode.title, symbol: mode.symbol) { actions.startVideo(mode) }
                    .accessibilityLabel("Enregistrer une vidéo : \(mode.title)")
            }
        }
    }
}

struct RecordingClock: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            Text(TimeFormat.clock(max(0, context.date.timeIntervalSince(start))))
                .monospacedDigit()
        }
    }
}

private struct VideoActions: View {
    let clip: VideoClip
    private var url: URL { clip.url }
    @Environment(NotchActions.self) private var actions
    @Environment(NotchState.self) private var state

    var body: some View {
        HStack(spacing: 21) {
            VideoCarousel(clip: clip)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    Text(state.video.library.clips.count > 1 ? clip.title : "Dernière vidéo")
                        .font(.system(size: 15, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    IconButton(symbol: "folder", label: "Afficher dans le Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    IconButton(symbol: "trash", label: "Mettre la vidéo à la corbeille") {
                        state.video.discard(url)
                    }
                }
                Spacer()
                fileActions.id(url)
                Spacer()
                newRecording
            }
            .frame(height: 112)
        }
    }

    private var fileActions: some View {
        HStack(spacing: 7) {
            PillButton(title: "Ouvrir", symbol: "play.fill", style: .primary) {
                state.video.open(url)
            }
            PillButton(title: "Copier", symbol: "doc.on.doc") { actions.copyVideo(url) }
            ShareLink(item: url) {
                Label("Partager", systemImage: "square.and.arrow.up")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(.white.opacity(0.12), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle())
        }
    }

    private var newRecording: some View {
        Menu {
            ForEach(CaptureService.Mode.allCases) { mode in
                Button(mode.title, systemImage: mode.symbol) { actions.startVideo(mode) }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "record.circle")
                    .accessibilityHidden(true)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemRed))
                Text("Nouvelle vidéo")
                    .font(.system(size: 12, weight: .semibold))
                Image(systemName: "chevron.down")
                    .accessibilityHidden(true)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .frame(height: 29)
            .background(.white.opacity(0.09), in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PressScaleStyle())
        .fixedSize()
        .accessibilityLabel("Nouvelle vidéo")
    }
}
