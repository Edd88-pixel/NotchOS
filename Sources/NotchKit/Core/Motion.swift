import SwiftUI

/// The motion vocabulary of the notch. One owner for every curve.
enum Motion {
    /// Opening: a spring with barely any overshoot — the surface settles, it does not bounce.
    static let open = Animation.spring(response: 0.40, dampingFraction: 0.86)
    /// Closing is quicker and critically damped so the concave corners never "breathe".
    static let close = Animation.spring(response: 0.30, dampingFraction: 1.0)
    /// Resizing between pages or compact states.
    static let resize = Animation.spring(response: 0.34, dampingFraction: 0.92)
    /// Reduce Motion: no travel, only a short fade-like settle.
    static let reduced = Animation.easeOut(duration: 0.16)

    static let contentIn = Animation.easeOut(duration: 0.22).delay(0.05)
    static let contentOut = Animation.easeOut(duration: 0.10)
    static let press = Animation.easeOut(duration: 0.12)
}

/// Opacity + small blur + scale from the top: content materialises inside the
/// growing surface instead of appearing at once.
struct RevealModifier: ViewModifier {
    let progress: Double
    let reduced: Bool

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: reduced ? 0 : (1 - progress) * 4)
            .scaleEffect(reduced ? 1 : 0.96 + 0.04 * progress, anchor: .top)
    }
}

extension AnyTransition {
    static func reveal(reduced: Bool) -> AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: RevealModifier(progress: 0, reduced: reduced),
                identity: RevealModifier(progress: 1, reduced: reduced)
            ).animation(reduced ? Motion.reduced : Motion.contentIn),
            removal: .opacity.animation(Motion.contentOut)
        )
    }
}
