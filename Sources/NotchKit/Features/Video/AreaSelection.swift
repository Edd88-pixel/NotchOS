import AppKit

/// A flipped view uses the same top-left coordinates as SCStreamConfiguration.sourceRect.
final class AreaSelection: NSView {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    private var anchor: CGPoint?
    private var selection: CGRect = .zero
    private var pending: CheckedContinuation<CGRect?, Never>?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    static func select(on screen: NSScreen) async -> CGRect? {
        let panel = Panel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = AreaSelection(frame: CGRect(origin: .zero, size: screen.frame.size))
        panel.contentView = view
        panel.setFrame(screen.frame, display: true)
        defer { panel.orderOut(nil) }
        return await withCheckedContinuation {
            view.pending = $0
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(view)
        }
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.34).setFill()
        bounds.fill(using: .copy)
        if !selection.isEmpty {
            NSColor.clear.setFill()
            selection.fill(using: .copy)
            NSColor.white.setStroke()
            NSBezierPath(rect: selection).stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        anchor = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let anchor else { return }
        let point = convert(event.locationInWindow, from: nil)
        selection = Self.region(from: anchor, to: point, bounds: bounds)
        needsDisplay = true
    }

    static func region(from start: CGPoint, to end: CGPoint, bounds: CGRect) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
               width: abs(end.x - start.x), height: abs(end.y - start.y)).integral.intersection(bounds)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        finish(selection.isEmpty ? nil : selection)
    }

    override func cancelOperation(_ sender: Any?) { finish(nil) }
    override func rightMouseDown(with event: NSEvent) { finish(nil) }

    private func finish(_ rect: CGRect?) {
        pending?.resume(returning: rect)
        pending = nil
    }
}
