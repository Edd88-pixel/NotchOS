import SwiftUI

/// The ways to capture, then the captures kept in the notch: a strip of
/// thumbnails and the actions of the selected one, like the CleanShot overlay.
struct CapturePage: View {
    @Environment(CaptureService.self) private var capture
    @Environment(CaptureLibrary.self) private var library
    @Environment(NotchActions.self) private var actions

    var body: some View {
        Group {
            if !library.captures.isEmpty {
                // Kept captures stay reachable; a new capture asks for the permission itself.
                CaptureTray()
            } else if !capture.hasPermission {
                PageMessage(symbol: "rectangle.dashed.badge.record", title: "Autorisez l’enregistrement de l’écran pour capturer") {
                    PillButton(title: "Autoriser", symbol: "lock.open") { capture.requestPermission() }
                }
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(CaptureService.Mode.allCases) { mode in
                            CaptureModeButton(title: mode.title, symbol: mode.symbol) { actions.startCapture(.single(mode)) }
                        }
                        CaptureModeButton(title: "Page", symbol: "arrow.up.and.down.text.horizontal") {
                            actions.startCapture(.page)
                        }
                        .help("Sélectionner la zone à faire défiler automatiquement")
                    }
                    ErrorLine(message: capture.lastError ?? library.lastError)
                }
            }
        }
        .onAppear {
            capture.refreshPermission()
            library.forgetMissingFiles()
        }
    }
}

private struct CaptureTray: View {
    @Environment(CaptureService.self) private var capture
    @Environment(CaptureLibrary.self) private var library
    @Environment(NotchActions.self) private var actions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(CaptureService.Mode.allCases) { mode in
                    PillButton(title: mode.title, symbol: mode.symbol) { actions.startCapture(.single(mode)) }
                }
                PillButton(title: "Page", symbol: "arrow.up.and.down.text.horizontal") { actions.startCapture(.page) }
                    .help("Sélectionner la zone à faire défiler automatiquement")
                Spacer()
                ErrorLine(message: capture.lastError ?? library.lastError)
            }
            HStack(spacing: 16) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(library.captures) { item in
                            CaptureThumbnail(capture: item, isSelected: library.selected?.id == item.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
                if let selected = library.selected {
                    CaptureActions(capture: selected)
                        .frame(width: 196)
                }
            }
        }
    }
}

private struct CaptureThumbnail: View {
    let capture: Capture
    let isSelected: Bool
    @Environment(CaptureLibrary.self) private var library
    @Environment(NotchActions.self) private var actions

    var body: some View {
        Image(nsImage: capture.image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 112, height: 70)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? .white : .white.opacity(0.12), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture(count: 2) { actions.annotate(capture) }
            .simultaneousGesture(TapGesture().onEnded { library.selectedID = capture.id })
            .onDrag { NSItemProvider(object: capture.url as NSURL) }
            .help("Double-cliquez pour annoter, glissez vers une autre app")
            .accessibilityElement()
            .accessibilityLabel("Capture du \(capture.date.formatted(date: .abbreviated, time: .shortened))")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { library.selectedID = capture.id }
            .accessibilityAction(named: "Annoter") { actions.annotate(capture) }
    }
}

private struct CaptureActions: View {
    let capture: Capture
    @Environment(CaptureLibrary.self) private var library
    @Environment(NotchActions.self) private var actions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PillButton(title: "Copier", symbol: "doc.on.doc", style: .primary) { actions.copyCapture(capture) }
                PillButton(title: "Annoter", symbol: "pencil.tip") { actions.annotate(capture) }
            }
            HStack(spacing: 0) {
                IconButton(symbol: "square.and.arrow.down", label: "Enregistrer dans les captures") { actions.saveCapture(capture) }
                IconButton(symbol: "arrow.up.forward.app", label: "Ouvrir dans Aperçu") { library.openInPreview(capture) }
                IconButton(symbol: AirDropSymbol.name, label: "AirDrop") { library.airDrop(capture) }
                    .disabled(!library.canAirDrop(capture))
                IconButton(symbol: "trash", label: "Supprimer la capture") { library.discard(capture) }
            }
            .padding(.horizontal, -6)
        }
    }
}

private struct ErrorLine: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemRed))
        }
    }
}

struct CaptureModeButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(isHovered ? 0.14 : 0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .accessibilityLabel("Capturer : \(title)")
    }
}

enum AirDropSymbol {
    /// SF Symbols ships no public AirDrop glyph; this is the closest native one.
    static let name = "dot.radiowaves.left.and.right"
}
