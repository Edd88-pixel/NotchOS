import AppKit
import SwiftUI

/// Four bars bouncing while audio plays. Driven by Core Animation in the render
/// server, so the app itself does no per-frame work while music plays.
struct PlaybackIndicator: NSViewRepresentable {
    let isPlaying: Bool
    let tint: NSColor
    let reducedMotion: Bool

    func makeNSView(context: Context) -> IndicatorView { IndicatorView() }

    func updateNSView(_ view: IndicatorView, context: Context) {
        view.update(isPlaying: isPlaying, tint: tint, animated: !reducedMotion)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: IndicatorView, context: Context) -> CGSize? {
        IndicatorView.size
    }
}

final class IndicatorView: NSView {
    static let size = CGSize(width: 16, height: 14)
    private let bars: [CALayer] = (0..<4).map { _ in CALayer() }
    private var state: (Bool, NSColor, Bool)?

    // Each bar gets its own range and period so the motion never looks looped.
    private let ranges: [(CGFloat, CGFloat)] = [(0.35, 0.9), (0.55, 1.0), (0.3, 0.75), (0.45, 0.95)]
    private let periods: [CFTimeInterval] = [0.52, 0.44, 0.61, 0.48]

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        wantsLayer = true
        for (index, bar) in bars.enumerated() {
            bar.cornerRadius = 1.25
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.frame = CGRect(x: CGFloat(index) * 4.3, y: 0, width: 2.5, height: Self.size.height)
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize { Self.size }

    func update(isPlaying: Bool, tint: NSColor, animated: Bool) {
        if let state, state.0 == isPlaying, state.1 == tint, state.2 == animated { return }
        state = (isPlaying, tint, animated)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.backgroundColor = tint.cgColor
            bar.removeAllAnimations()
            let (low, high) = ranges[index]
            if isPlaying && animated {
                let animation = CABasicAnimation(keyPath: "transform.scale.y")
                animation.fromValue = low
                animation.toValue = high
                animation.duration = periods[index]
                animation.autoreverses = true
                animation.repeatCount = .infinity
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                animation.timeOffset = Double(index) * 0.13
                bar.add(animation, forKey: "level")
                bar.transform = CATransform3DMakeScale(1, low, 1)
            } else {
                // Paused: short even bars. Reduce Motion while playing: still, varied bars.
                let scale = isPlaying ? (low + high) / 2 : 0.22
                bar.transform = CATransform3DMakeScale(1, scale, 1)
            }
        }
        CATransaction.commit()
    }
}
