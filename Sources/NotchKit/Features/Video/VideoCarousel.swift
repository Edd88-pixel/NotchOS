import SwiftUI

struct VideoCarousel: View {
    let clip: VideoClip
    @Environment(NotchState.self) private var state

    var body: some View {
        let library = state.video.library
        VideoPreview(clip: clip)
            .id(clip.url)
            .onDrag { NSItemProvider(object: clip.url as NSURL) }
            .overlay(alignment: .top) {
                if library.clips.count > 1 {
                    HStack(spacing: 1) {
                        arrow("chevron.left", "Vidéo précédente", step: -1)
                        Text("\(library.index + 1) sur \(library.clips.count)")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                        arrow("chevron.right", "Vidéo suivante", step: 1)
                    }
                    .background(.black.opacity(0.82), in: Capsule())
                    .padding(.top, 5)
                }
            }
            .background {
                if library.clips.count > 1 {
                    VideoScrollArea { state.video.move(by: $0) }
                }
            }
    }

    private func arrow(_ symbol: String, _ label: String, step: Int) -> some View {
        let library = state.video.library
        return IconButton(symbol: symbol, label: label, size: 10, frame: 26, isProminent: true) {
            state.video.move(by: step)
        }
        .disabled(!library.clips.indices.contains(library.index + step))
    }
}

/// Keep the thumbnail's click and drag gestures intact. Only horizontal scroll
/// events inside its bounds belong to the carousel.
private struct VideoScrollArea: NSViewRepresentable {
    let move: (Int) -> Void

    func makeNSView(context: Context) -> ScrollView {
        ScrollView()
    }

    func updateNSView(_ view: ScrollView, context: Context) {
        view.move = move
    }

    final class ScrollView: NSView {
        var move: ((Int) -> Void)?
        private var monitor: Any?
        private var swipe = VideoSwipe()

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                let consumed = MainActor.assumeIsolated {
                    guard let self, event.window === self.window,
                          self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else { return false }
                    let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                    if event.momentumPhase.isEmpty,
                       let step = self.swipe.consume(delta: horizontal ? event.scrollingDeltaX : 0, phase: event.phase) {
                        self.move?(step)
                    }
                    return horizontal
                }
                return consumed ? nil : event
            }
        }
    }
}

struct VideoSwipe {
    private var distance: CGFloat = 0
    private var moved = false

    mutating func consume(delta: CGFloat, phase: NSEvent.Phase) -> Int? {
        if phase.isEmpty { return delta == 0 ? nil : (delta < 0 ? 1 : -1) }
        if phase.contains(.began) || phase.contains(.ended) || phase.contains(.cancelled) {
            distance = 0
            moved = false
        }
        guard !moved, phase.contains(.began) || phase.contains(.changed) else { return nil }
        distance += delta
        guard abs(distance) >= 24 else { return nil }
        moved = true
        return distance < 0 ? 1 : -1
    }
}
