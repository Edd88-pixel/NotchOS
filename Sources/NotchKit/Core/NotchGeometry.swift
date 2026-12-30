import AppKit

/// Physical description of the notch on the screen NotchOS lives on.
/// Everything else (window frame, hover zones, panel sizes) derives from it.
struct NotchGeometry: Equatable {
    /// Screen frame in global AppKit coordinates (origin bottom-left).
    let screenFrame: CGRect
    /// Size of the hardware notch, or of the virtual one on screens without notch.
    let notchSize: CGSize
    /// Horizontal center of the notch in global coordinates.
    let centerX: CGFloat
    let hasHardwareNotch: Bool

    /// Room kept around the largest surface so its shadow is never clipped.
    static let windowMargin: CGFloat = 24
    static let openWidth: CGFloat = 640
    static let maxOpenContentHeight: CGFloat = 200
    static let earRadius: CGFloat = 12

    init(screen: NSScreen) {
        let frame = screen.frame
        screenFrame = frame
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           screen.safeAreaInsets.top > 0 {
            let width = right.minX - left.maxX
            notchSize = CGSize(width: width, height: screen.safeAreaInsets.top)
            centerX = frame.minX + left.maxX + width / 2
            hasHardwareNotch = true
        } else {
            // Screens without a notch get a slim virtual one sitting in the menu bar.
            let menuBarHeight = max(frame.maxY - screen.visibleFrame.maxY, 24)
            notchSize = CGSize(width: 190, height: menuBarHeight)
            centerX = frame.midX
            hasHardwareNotch = false
        }
    }

    var windowFrame: CGRect {
        let width = Self.openWidth + Self.windowMargin * 2
        let height = notchSize.height + Self.maxOpenContentHeight + Self.windowMargin
        return CGRect(x: centerX - width / 2, y: screenFrame.maxY - height, width: width, height: height)
    }

    /// Rect, in global coordinates, of a surface of `size` hanging from the top edge.
    func screenRect(for size: CGSize) -> CGRect {
        CGRect(x: centerX - size.width / 2, y: screenFrame.maxY - size.height, width: size.width, height: size.height)
    }

    /// Zone that reacts to a file being dragged towards the notch.
    var dragApproachRect: CGRect {
        screenRect(for: CGSize(width: Self.openWidth, height: notchSize.height + 90))
    }
}
