import SwiftUI

/// Open panel: navigation sits in the menu-bar band left of the hardware
/// notch, the page fills the space below.
struct ExpandedNotch: View {
    let artworkSpace: Namespace.ID

    @Environment(NotchState.self) private var state
    @Environment(NotchActions.self) private var actions
    @Environment(AppSettings.self) private var settings

    static let horizontalInset: CGFloat = NotchGeometry.earRadius + 18

    var body: some View {
        VStack(spacing: 0) {
            header
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .padding(.horizontal, Self.horizontalInset)
                .padding(.top, 6)
                .padding(.bottom, 16)
        }
    }

    private var header: some View {
        let notchWidth = state.geometry.notchSize.width
        return HStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(state.visiblePages) { page in
                    NavigationIcon(page: page, isSelected: state.page == page,
                                   hasVideo: page == .video && state.video.clip != nil) {
                        actions.show(page)
                    }
                }
            }
            Spacer(minLength: notchWidth + 16)
            IconButton(symbol: "gearshape", label: "Réglages de NotchOS", size: 12) {
                actions.openSettings()
            }
        }
        .padding(.horizontal, Self.horizontalInset - 6)
        .frame(height: state.geometry.notchSize.height)
    }

    @ViewBuilder
    private var page: some View {
        Group {
            switch state.page {
            case .music: MusicPage(artworkSpace: artworkSpace)
            case .shelf: ShelfPage()
            case .video: VideoPage()
            case .capture: CapturePage()
            case .utilities: UtilitiesPage()
            }
        }
        .id(state.page)
        .transition(.reveal(reduced: settings.reducesMotion))
    }
}

/// A filled camera highlights the selected video page when a clip is available.
private struct NavigationIcon: View {
    let page: NotchPage
    let isSelected: Bool
    let hasVideo: Bool
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let highlightsVideo = isSelected && hasVideo
        let tint = highlightsVideo ? Color(nsColor: .systemRed) : Color.white
        let normalStyle = isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)
        return Button(action: action) {
            Image(systemName: highlightsVideo ? "video.fill" : page.symbol)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(highlightsVideo ? AnyShapeStyle(tint) : normalStyle)
                .frame(width: 28, height: 24)
                .background(
                    Capsule().fill(tint.opacity(isSelected ? (contrast == .increased ? 0.32 : 0.16) : (isHovered ? 0.08 : 0)))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help(page.title)
        .accessibilityLabel(page.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
