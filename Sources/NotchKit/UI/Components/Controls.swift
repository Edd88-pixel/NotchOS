import SwiftUI

/// Icon-only control used across the panel: SF Symbol, local hover wash,
/// press feedback. Only the pointed control reacts.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 13
    var weight: Font.Weight = .semibold
    var frame: CGFloat = 28
    var isProminent = false
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(isProminent ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: frame, height: frame)
                .background(Circle().fill(.white.opacity(isHovered && isEnabled ? 0.1 : 0)))
                .opacity(isEnabled ? 1 : 0.35)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Text + symbol control for secondary actions inside a page.
struct PillButton: View {
    let title: String
    let symbol: String
    var style: Style = .quiet
    let action: () -> Void

    enum Style { case quiet, primary, positive }

    @State private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .labelStyle(.titleAndIcon)
                .foregroundStyle(foreground)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(Capsule().fill(background))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
    }

    private var foreground: Color {
        switch style {
        case .quiet: .white
        case .primary: .black
        case .positive: .black
        }
    }

    private var background: Color {
        switch style {
        case .quiet: .white.opacity((isHovered ? 0.18 : 0.12) * (contrast == .increased ? 2 : 1))
        case .primary: .white.opacity(isHovered ? 1 : 0.92)
        case .positive: Color(nsColor: .systemGreen).opacity(isHovered ? 1 : 0.9)
        }
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// Thin capsule track with a draggable fill — playback position and volume.
/// It thickens under the pointer, like the macOS media controls.
struct CapsuleSlider: View {
    let value: Double
    var onScrub: ((Double) -> Void)?
    var onCommit: ((Double) -> Void)?
    var label: String

    var step: Double = 0.05

    @State private var isHovered = false
    @State private var dragValue: Double?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let shown = min(max(dragValue ?? value, 0), 1)
            let height: CGFloat = isHovered || dragValue != nil ? 6 : 4
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(contrast == .increased ? 0.4 : 0.2))
                Capsule().fill(.white.opacity(0.92))
                    .frame(width: max(height, proxy.size.width * shown))
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let fraction = min(max(gesture.location.x / proxy.size.width, 0), 1)
                        dragValue = fraction
                        onScrub?(fraction)
                    }
                    .onEnded { gesture in
                        let fraction = min(max(gesture.location.x / proxy.size.width, 0), 1)
                        onCommit?(fraction)
                        dragValue = nil
                    }
            )
            .animation(.easeOut(duration: 0.15), value: height)
        }
        .frame(height: 14)
        .onHover { isHovered = $0 }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { direction in
            let next = min(max(value + (direction == .increment ? step : -step), 0), 1)
            onCommit?(next)
        }
    }
}
