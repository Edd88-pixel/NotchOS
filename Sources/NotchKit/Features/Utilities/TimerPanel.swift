import SwiftUI

/// The iOS Control Center timer: a minute ruler that scrolls under a fixed
/// marker, "Lancer le minuteur" and the duration in large light figures.
/// Once started the panel folds and the countdown lives on the closed notch.
struct TimerPanel: View {
    @Environment(QuickTimer.self) private var timer

    var body: some View {
        if timer.isActive {
            RunningTimer()
                .transition(.opacity)
        } else {
            TimerSetup()
                .transition(.opacity)
        }
    }
}

private let timerOrange = Color(nsColor: .systemOrange)

private struct TimerSetup: View {
    @Environment(QuickTimer.self) private var timer
    @Environment(NotchActions.self) private var actions

    var body: some View {
        let minutes = max(Int(timer.draft / 60), 1)
        VStack(spacing: 6) {
            MinuteRuler(minutes: minutes) { timer.draft = TimeInterval($0 * 60) }
            HStack(alignment: .center) {
                Button { actions.startTimer(TimeInterval(minutes * 60)) } label: {
                    Text("Lancer le minuteur")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(timerOrange)
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .background(Capsule().fill(timerOrange.opacity(0.2)))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle())
                Spacer()
                Text(TimeFormat.clock(TimeInterval(minutes * 60)))
                    .font(.system(size: 34, weight: .light).monospacedDigit())
                    .foregroundStyle(timerOrange)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.12), value: minutes)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Horizontal ruler, one tick per minute, a figure every five. Trackpad
/// scrolling or a drag moves it under the fixed marker, one minute per tick;
/// ticks up to the marker are bright, the rest dimmed, both ends fade out.
private struct MinuteRuler: View {
    let minutes: Int
    let onChange: (Int) -> Void

    static let range = 1...120
    static let spacing: CGFloat = 10

    @State private var dragOrigin: Int?
    @State private var scrollAccumulator: CGFloat = 0
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    // The ruler starts at 0, as on iOS; 0 itself cannot be selected.
                    ForEach(0...Self.range.upperBound, id: \.self) { minute in
                        Tick(minute: minute, isFilled: minute <= minutes)
                            .frame(width: Self.spacing)
                    }
                }
                .fixedSize()
                .offset(x: proxy.size.width / 2 - Self.spacing / 2 - CGFloat(minutes) * Self.spacing)
                .frame(width: proxy.size.width, alignment: .leading)
                .animation(settings.reducesMotion ? nil : .spring(response: 0.28, dampingFraction: 0.9), value: minutes)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { gesture in
                            let origin = dragOrigin ?? minutes
                            dragOrigin = origin
                            select(origin - Int((gesture.translation.width / Self.spacing).rounded()))
                        }
                        .onEnded { _ in dragOrigin = nil }
                )
                .overlay(ScrollWheelReader { delta in
                    scrollAccumulator += delta
                    let steps = Int(scrollAccumulator / Self.spacing)
                    guard steps != 0 else { return }
                    scrollAccumulator -= CGFloat(steps) * Self.spacing
                    select(minutes + steps)
                })
            }
            .clipped()
            .mask(
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                            .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .frame(height: 50)
            Image(systemName: "triangle.fill")
                .font(.system(size: 9))
                .foregroundStyle(timerOrange)
        }
        .accessibilityElement()
        .accessibilityLabel("Durée du minuteur")
        .accessibilityValue("\(minutes) minutes")
        .accessibilityAdjustableAction { direction in
            select(minutes + (direction == .increment ? 1 : -1))
        }
    }

    private func select(_ minute: Int) {
        let clamped = min(max(minute, Self.range.lowerBound), Self.range.upperBound)
        guard clamped != minutes else { return }
        onChange(clamped)
        // Force Touch trackpad: a light detent per minute, a firmer one on each
        // labelled step (every 5) and at both ends of the ruler.
        let firm = clamped % 5 == 0 || clamped == Self.range.lowerBound || clamped == Self.range.upperBound
        NSHapticFeedbackManager.defaultPerformer.perform(firm ? .levelChange : .alignment, performanceTime: .now)
    }
}

/// Trackpad and mouse-wheel scrolling, horizontal or vertical, in points.
private struct ScrollWheelReader: NSViewRepresentable {
    let action: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrollWheelView {
        let view = ScrollWheelView()
        view.action = action
        return view
    }

    func updateNSView(_ view: ScrollWheelView, context: Context) { view.action = action }
}

private final class ScrollWheelView: NSView {
    var action: ((CGFloat) -> Void)?

    /// Only scroll events stop here; drags reach the SwiftUI gesture below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
    }

    override func scrollWheel(with event: NSEvent) {
        let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        // Content follows the fingers: swiping left brings higher minutes under the marker.
        let delta = horizontal ? -event.scrollingDeltaX : -event.scrollingDeltaY
        action?(event.hasPreciseScrollingDeltas ? delta : delta * 10)
    }
}

private struct Tick: View {
    let minute: Int
    let isFilled: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 6) {
            Text(minute % 5 == 0 ? "\(minute)" : " ")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .fixedSize()
                .frame(height: 14)
            Capsule()
                .frame(width: 2.5, height: 28)
        }
        .foregroundStyle(timerOrange.opacity(isFilled ? 1 : (contrast == .increased ? 0.6 : 0.35)))
    }
}

/// Symmetric like the iPhone: cancel, time left with the time it rings, pause.
private struct RunningTimer: View {
    @Environment(QuickTimer.self) private var timer

    var body: some View {
        HStack(alignment: .center) {
            RoundControl(symbol: "xmark", label: "Annuler", tint: Color(white: 0.8), action: timer.stop)
            Spacer(minLength: 12)
            VStack(spacing: 2) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(TimeFormat.clock(timer.remaining(at: context.date).rounded(.up)))
                        .font(.system(size: 44, weight: .light).monospacedDigit())
                        .foregroundStyle(timer.isRunning ? timerOrange : .secondary)
                        .contentTransition(.numericText(countsDown: true))
                }
                if let end = timer.endDate {
                    Label(end.formatted(date: .omitted, time: .shortened), systemImage: "bell.fill")
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Sonne à \(end.formatted(date: .omitted, time: .shortened))")
                } else {
                    Text("En pause")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            if timer.isRunning {
                RoundControl(symbol: "pause.fill", label: "Pause", tint: timerOrange, action: timer.pause)
            } else {
                RoundControl(symbol: "play.fill", label: "Reprendre", tint: timerOrange, action: timer.resume)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// Round control in the style of the iPhone timer: tinted disc, tinted glyph.
struct RoundControl: View {
    let symbol: String
    let label: String
    let tint: Color
    var size: CGFloat = 40
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(tint.opacity(isHovered ? 0.32 : 0.22)))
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
