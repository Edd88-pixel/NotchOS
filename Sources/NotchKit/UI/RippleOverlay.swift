import AppKit
import QuartzCore
import SwiftUI

/// The AirDrop / NameDrop moment, adapted to the notch: a soft light blooms
/// under the notch and waves in its silhouette spread out, round off and fade.
/// Everything is Core Animation, run by the render server at the display's
/// refresh rate; the window ignores the mouse and is prepared ahead of time.
final class RippleOverlay {
    private let window: NSPanel
    private let rippleView = RippleLayerView()
    private var hideTask: Task<Void, Never>?

    static let size = CGSize(width: 860, height: 340)

    init() {
        window = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // Just under the notch panel (.mainMenu + 3): the waves leave from its edge.
        window.level = .mainMenu + 2
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.animationBehavior = .none
        window.contentView = rippleView
    }

    func play(geometry: NotchGeometry) {
        hideTask?.cancel()
        window.setFrame(CGRect(x: geometry.centerX - Self.size.width / 2, y: geometry.screenFrame.maxY - Self.size.height,
                               width: Self.size.width, height: Self.size.height), display: false)
        window.orderFrontRegardless()
        rippleView.play(notchSize: geometry.notchSize)
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(RippleLayerView.totalDuration))
            guard !Task.isCancelled else { return }
            self?.window.orderOut(nil)
        }
    }
}

final class RippleLayerView: NSView {
    /// One wave = three strokes sharing a path: a wide faint halo, a thin dark
    /// rim that keeps it readable on light wallpapers, and the bright line.
    private struct Wave {
        let halo = CAShapeLayer()
        let rim = CAShapeLayer()
        let line = CAShapeLayer()
        var layers: [CAShapeLayer] { [halo, rim, line] }
    }

    private let bloom = CAGradientLayer()
    private let waves: [Wave] = (0..<3).map { _ in Wave() }

    static let waveDuration: CFTimeInterval = 1.5
    static let stagger: CFTimeInterval = 0.16
    static var totalDuration: Double { waveDuration + stagger * 2 + 0.1 }

    /// Gentle ease-out for the travel: no jump at the start, no crawl at the end.
    private let travel = CAMediaTimingFunction(controlPoints: 0.25, 0.6, 0.3, 1)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        bloom.type = .radial
        bloom.colors = [NSColor.white.withAlphaComponent(0.5).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        bloom.startPoint = CGPoint(x: 0.5, y: 0.5)
        bloom.endPoint = CGPoint(x: 1, y: 1)
        bloom.opacity = 0
        layer?.addSublayer(bloom)
        for wave in waves {
            style(wave.halo, color: NSColor.white.withAlphaComponent(0.22), width: 10)
            style(wave.rim, color: NSColor.black.withAlphaComponent(0.14), width: 3.6)
            style(wave.line, color: .white, width: 2.2)
            wave.layers.forEach { layer?.addSublayer($0) }
        }
    }

    convenience init() { self.init(frame: CGRect(origin: .zero, size: RippleOverlay.size)) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func style(_ shape: CAShapeLayer, color: NSColor, width: CGFloat) {
        shape.fillColor = nil
        shape.strokeColor = color.cgColor
        shape.lineWidth = width
        shape.lineJoin = .round
        shape.opacity = 0
    }

    func play(notchSize: CGSize) {
        let bounds = self.bounds
        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bloom.frame = CGRect(x: bounds.midX - 260, y: bounds.maxY - 230, width: 520, height: 300)
        waves.flatMap(\.layers).forEach { $0.frame = bounds }
        CATransaction.commit()

        let bloomGroup = CAAnimationGroup()
        bloomGroup.animations = [
            Self.basic("transform.scale", from: 0.35, to: 1.1, timing: travel),
            Self.keyframes("opacity", values: [0, 1, 0], times: [0, 0.15, 1]),
        ]
        bloomGroup.duration = 1.5
        bloom.add(bloomGroup, forKey: "bloom")

        let start = path(width: notchSize.width * 1.04, height: notchSize.height * 1.08, top: 8, bottom: 20, in: bounds)
        let end = path(width: notchSize.width * 3.1, height: notchSize.height * 7.2, top: 22, bottom: 150, in: bounds)
        for (index, wave) in waves.enumerated() {
            for shape in wave.layers {
                let group = CAAnimationGroup()
                group.animations = [
                    Self.basic("path", from: start, to: end, timing: travel),
                    Self.basic("lineWidth", from: shape.lineWidth, to: max(shape.lineWidth * 0.55, 1.2), timing: travel),
                    // Opacity on its own, linear clock: quick in, long even fade.
                    Self.keyframes("opacity", values: [0, 1, 0.6, 0], times: [0, 0.08, 0.5, 1]),
                ]
                group.duration = Self.waveDuration
                group.beginTime = now + Double(index) * Self.stagger
                group.fillMode = .backwards
                shape.add(group, forKey: "wave")
            }
        }
    }

    /// NotchShape geometry, hanging from the top edge of the view (AppKit y-up).
    private func path(width: CGFloat, height: CGFloat, top: CGFloat, bottom: CGFloat, in bounds: CGRect) -> CGPath {
        let rect = CGRect(x: bounds.midX - width / 2, y: 0, width: width, height: height)
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.maxY)
        return NotchShape(topRadius: top, bottomRadius: bottom).path(in: rect).applying(flip).cgPath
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
