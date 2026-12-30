import AppKit
import QuartzCore

/// After a capture, the thumbnail appears in the middle of the screen, then
/// shrinks and travels into the notch, where the preview opens — the iPhone
/// screenshot gesture, aimed at the notch instead of the corner.
final class CaptureFlight {
    private let window: NSPanel
    private let imageLayer = CALayer()
    private var finishTask: Task<Void, Never>?

    static let duration: CFTimeInterval = 0.62

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .mainMenu + 2
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.animationBehavior = .none
        let view = NSView()
        view.wantsLayer = true
        window.contentView = view
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.cornerCurve = .continuous
        imageLayer.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        imageLayer.borderWidth = 1
        view.layer?.addSublayer(imageLayer)
    }

    /// Plays the flight, then calls `landed` once the thumbnail reaches the notch.
    /// `fromFullScreen`: a screen capture starts at the size of the screen; area and
    /// window captures start centred, because `screencapture -i` does not report
    /// the rectangle the user selected.
    func play(_ image: NSImage, geometry: NotchGeometry, fromFullScreen: Bool, landed: @escaping () -> Void) {
        finishTask?.cancel()
        let screen = geometry.screenFrame
        window.setFrame(screen, display: false)
        window.orderFrontRegardless()

        let aspect = image.size.height > 0 ? image.size.width / image.size.height : screen.width / screen.height
        let startSize: CGSize
        let start: CGPoint
        if fromFullScreen {
            startSize = screen.size
            start = CGPoint(x: screen.width / 2, y: screen.height / 2)
        } else {
            // A third of the screen width, centred, as if lifted off the screen.
            let width = min(screen.width * 0.34, screen.height * 0.34 * aspect)
            startSize = CGSize(width: width, height: width / aspect)
            start = CGPoint(x: screen.width / 2, y: screen.height * 0.55)
        }
        // End: a sliver the width of the notch, tucked under it.
        let endScale = (geometry.notchSize.width * 0.6) / startSize.width
        let end = CGPoint(x: geometry.centerX - screen.minX, y: screen.height - geometry.notchSize.height / 2)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = image
        imageLayer.bounds = CGRect(origin: .zero, size: startSize)
        imageLayer.cornerRadius = 14
        imageLayer.position = end
        imageLayer.transform = CATransform3DMakeScale(endScale, endScale, 1)
        imageLayer.opacity = 0
        CATransaction.commit()

        let curve = CAMediaTimingFunction(controlPoints: 0.45, 0, 0.2, 1)
        let flight = CAAnimationGroup()
        flight.animations = [
            Self.basic("position", from: NSValue(point: start), to: NSValue(point: end), timing: curve),
            Self.basic("transform.scale", from: 1, to: endScale, timing: curve),
            Self.keyframes("opacity", values: [0, 1, 1, 0], times: [0, 0.12, 0.75, 1]),
        ]
        flight.duration = Self.duration
        imageLayer.add(flight, forKey: "flight")

        finishTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.duration * 0.8))
            guard !Task.isCancelled else { return }
            landed()
            try? await Task.sleep(for: .seconds(Self.duration * 0.3))
            self?.window.orderOut(nil)
        }
    }

    private static func basic(_ keyPath: String, from: Any, to: Any, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.timingFunction = timing
        return animation
    }

    private static func keyframes(_ keyPath: String, values: [Double], times: [NSNumber]) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.keyTimes = times
        return animation
    }
}
