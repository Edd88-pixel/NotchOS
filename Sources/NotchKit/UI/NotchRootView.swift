import SwiftUI

/// The whole surface: one black notch shape whose size and radii animate,
/// with compact or expanded content clipped inside it at every frame.
struct NotchRootView: View {
    @Environment(NotchState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(ShelfStore.self) private var shelf
    @Environment(NotchActions.self) private var actions
    @Namespace private var artworkSpace

    var body: some View {
        let size = state.surfaceSize
        let shape = NotchShape(topRadius: state.topRadius, bottomRadius: state.bottomRadius)

        ZStack(alignment: .top) {
            shape.fill(.black)
            if state.isOpen {
                ExpandedNotch(artworkSpace: artworkSpace)
                    .transition(.reveal(reduced: settings.reducesMotion))
            } else if let compact = state.compactContent {
                CompactNotch(content: compact, artworkSpace: artworkSpace)
                    .transition(.opacity.animation(Motion.contentOut))
            }
            if !state.isOpen, state.transient == .timerFinished {
                TimerFinishedRim(rim: NotchRim(topRadius: state.topRadius, bottomRadius: state.bottomRadius),
                                 reduced: settings.reducesMotion)
                    .transition(.opacity.animation(Motion.contentOut))
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .shadow(color: .black.opacity(state.isOpen ? 0.4 : 0), radius: 12, y: 5)
        .opacity(isInvisibleAtRest ? 0 : 1)
        .onHover { _ in actions.surfaceHoverChanged() }
        .onDrop(of: ShelfStore.acceptedTypes, isTargeted: dropTargeted) { providers in
            let accepted = shelf.add(providers)
            if accepted { actions.show(.shelf) }
            return accepted
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(settings.reducesMotion ? Motion.reduced : Motion.resize, value: state.compactContent)
        .environment(\.colorScheme, .dark)
        .tint(.white)
    }

    /// Screens without a hardware notch show nothing until there is something to show.
    private var isInvisibleAtRest: Bool {
        !state.geometry.hasHardwareNotch && !state.isOpen && state.compactContent == nil
    }

    private var dropTargeted: Binding<Bool> {
        Binding(get: { state.isDropTargeted }, set: { state.isDropTargeted = $0 })
    }
}

/// A finished timer: an orange rim breathes three times along the notch edge,
/// then stays lit until the panel is opened. Still in Reduce Motion.
private struct TimerFinishedRim: View {
    let rim: NotchRim
    let reduced: Bool
    @State private var lit = false

    var body: some View {
        rim
            .stroke(Color(nsColor: .systemOrange), lineWidth: 4)
            .opacity(reduced ? 0.85 : (lit ? 0.95 : 0.2))
            .allowsHitTesting(false)
            .onAppear {
                guard !reduced else { return }
                withAnimation(.easeInOut(duration: 0.55).repeatCount(5, autoreverses: true)) { lit = true }
            }
    }
}
