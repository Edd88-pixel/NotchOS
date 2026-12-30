import SwiftUI

/// Now Playing, composed like the expanded Dynamic Island and the Control
/// Center player: identity on top, position across the full width, transport
/// centred at the bottom with the source on the left and volume on the right.
struct MusicPage: View {
    let artworkSpace: Namespace.ID

    @Environment(NowPlayingService.self) private var music
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if let track = music.track {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    artwork
                    TrackTitle(track: track, sourceName: music.sourceName)
                    Spacer(minLength: 12)
                    if music.isPlaying {
                        PlaybackIndicator(
                            isPlaying: true,
                            tint: NSColor(music.artworkTint.color),
                            reducedMotion: settings.reducesMotion
                        )
                        .padding(.trailing, 4)
                        .transition(.opacity)
                    }
                }
                PlaybackPosition(track: track)
                    .padding(.top, 12)
                ZStack {
                    TransportControls()
                    HStack {
                        SourceSwitcher()
                        Spacer()
                        VolumeControl()
                    }
                }
                .padding(.top, 6)
            }
        } else {
            NoPlayback(isUnavailable: music.availability == .unavailable)
        }
    }

    private var artwork: some View {
        ArtworkView(image: music.artwork, size: 52, radius: 10)
            .matchedGeometryEffect(id: "artwork", in: artworkSpace)
            .id(music.track?.key)
            .transition(settings.reducesMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            .animation(.easeOut(duration: 0.25), value: music.track?.key)
    }
}

private struct TrackTitle: View {
    let track: NowPlayingTrack
    let sourceName: String?
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            Text(track.artist.isEmpty ? (sourceName ?? "") : track.artist)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .help(track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)")
        .id(track.key)
        .transition(.reveal(reduced: settings.reducesMotion))
        .animation(.easeOut(duration: 0.25), value: track.key)
    }
}

private struct TransportControls: View {
    @Environment(NowPlayingService.self) private var music

    var body: some View {
        HStack(spacing: 18) {
            IconButton(symbol: "backward.fill", label: "Précédent", size: 17, frame: 36,
                       isProminent: true, action: music.previousTrack)
            IconButton(
                symbol: music.isPlaying ? "pause.fill" : "play.fill",
                label: music.isPlaying ? "Pause" : "Lecture",
                size: 24, frame: 40, isProminent: true,
                action: music.togglePlayPause
            )
            IconButton(symbol: "forward.fill", label: "Suivant", size: 17, frame: 36,
                       isProminent: true, action: music.nextTrack)
        }
    }
}

/// The app playing now, then the other apps that played recently: one click
/// goes back to Spotify after a video in the browser.
private struct SourceSwitcher: View {
    @Environment(NowPlayingService.self) private var music

    var body: some View {
        let others = music.history.others(than: music.track?.sourceBundleID)
        HStack(spacing: 2) {
            SourceButton()
            if !others.isEmpty {
                Rectangle()
                    .fill(.white.opacity(0.16))
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 4)
                ForEach(others) { source in
                    OtherSourceButton(source: source) { music.switchTo(source) }
                }
            }
            if let failed = music.history.failedResume {
                Button("Autoriser \(failed.name)") { music.history.openAutomationSettings() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemOrange))
                    .padding(.leading, 6)
                    .help("NotchOS n’a pas pu reprendre \(failed.name). Autorisez-le dans Réglages Système › Automatisation.")
            }
        }
    }
}

private struct OtherSourceButton: View {
    let source: MediaSource
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(nsImage: source.icon)
                .resizable()
                .frame(width: 20, height: 20)
                .opacity(isHovered ? 1 : 0.7)
                .overlay(alignment: .bottomTrailing) {
                    if source.canResume {
                        Image(systemName: "play.fill")
                            .font(.system(size: 6, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 11, height: 11)
                            .background(Circle().fill(.white))
                            .offset(x: 3, y: 3)
                    }
                }
                .padding(5)
                .background(Circle().fill(.white.opacity(isHovered ? 0.1 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help(label)
        .accessibilityLabel(label)
    }

    private var label: String {
        guard source.canResume else { return "Ouvrir \(source.name)" }
        return source.lastTitle.isEmpty
            ? "Reprendre dans \(source.name)"
            : "Reprendre « \(source.lastTitle) » dans \(source.name)"
    }
}

/// The app that plays, as its own icon — opens it.
private struct SourceButton: View {
    @Environment(NowPlayingService.self) private var music
    @State private var isHovered = false

    var body: some View {
        if let icon = music.sourceIcon, let name = music.sourceName {
            Button(action: music.openSource) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
                    .padding(5)
                    .background(Circle().fill(.white.opacity(isHovered ? 0.1 : 0)))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle())
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
            }
            .padding(.leading, -5)
            .help("Ouvrir \(name)")
            .accessibilityLabel("Ouvrir \(name)")
        }
    }
}

/// Elapsed, scrubber, remaining. Ticks once per second, only while visible and playing.
private struct PlaybackPosition: View {
    let track: NowPlayingTrack
    @Environment(NowPlayingService.self) private var music
    @State private var scrubPosition: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: music.isPlaying ? 1 : 3600)) { context in
            let position = scrubPosition ?? track.position(at: context.date, playing: music.isPlaying)
            let canSeek = track.duration > 0
            // Long videos show hours: give both labels room for "1:40:12".
            let labelWidth: CGFloat = track.duration >= 3600 ? 52 : 40
            HStack(spacing: 10) {
                Text(TimeFormat.clock(position))
                    .frame(width: labelWidth, alignment: .leading)
                CapsuleSlider(
                    value: canSeek ? position / track.duration : 0,
                    onScrub: { scrubPosition = $0 * track.duration },
                    onCommit: { fraction in
                        music.seek(to: fraction * track.duration)
                        scrubPosition = nil
                    },
                    label: "Position de lecture"
                )
                .disabled(!canSeek)
                Text(canSeek ? "-" + TimeFormat.clock(track.duration - position) : "")
                    .frame(width: labelWidth, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

private struct NoPlayback: View {
    let isUnavailable: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ArtworkView(image: nil, size: 52, radius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isUnavailable ? "Lecture en cours indisponible" : "Aucune lecture")
                        .font(.system(size: 15, weight: .semibold))
                    Text(isUnavailable
                         ? "macOS ne fournit pas les informations de lecture"
                         : "Spotify, Musique ou une vidéo dans le navigateur")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                VolumeControl()
            }
        }
    }
}
