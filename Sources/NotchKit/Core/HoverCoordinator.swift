import AppKit
import OSLog
import SwiftUI

/// Decides when the notch opens and closes, from mouse events only — no timer
/// runs while the pointer is elsewhere.
///
/// - Closed: a short intention delay before opening, so sweeping across the
///   menu bar does not pop the panel. A click on the notch opens immediately.
/// - Open: the panel stays while the pointer is inside the target surface plus a
///   small margin (hysteresis). Leaving starts a cancellable close delay.
/// - Hit-testing uses the target size, never the animated one, so a pointer
///   resting on an edge cannot make the surface oscillate.
final class HoverCoordinator {
    private let state: NotchState
    private let settings: AppSettings
    private weak var window: NotchWindow?

    private var monitors: [Any] = []
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    private var isDraggingFile = false
    /// Surface and page left behind by the last close, while its animation runs.
    private var closing: (rect: CGRect, page: NotchPage, until: Date)?
    private var shrinkTask: Task<Void, Never>?
    /// Set during an interactive capture so selecting near the top never reopens the panel.
    var isSuspended = false
    /// After a close commanded by a button, hover opens again only once the
    /// pointer has left the notch and come back.
    private var awaitsPointerExit = false

    static let intentionDelay: Duration = .milliseconds(90)
    /// With a full-screen app the menu bar is hidden and slides in from the same
    /// edge: wait a little longer so revealing it does not also unfold the notch.
    static let fullScreenIntentionDelay: Duration = .milliseconds(260)
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "Presentation")

    init(state: NotchState, settings: AppSettings, window: NotchWindow) {
        self.state = state
        self.settings = settings
        self.window = window
    }

    func start() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, isLocal: false) }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, isLocal: true) }
            return event
        }) {
            monitors.append(local)
        }
    }

    // MARK: Commands

    func open(page: NotchPage? = nil, pinned: Bool = false) {
        openTask?.cancel()
        openTask = nil
        cancelClose()
        prepareWindowForChange()
        withAnimation(settings.reducesMotion ? Motion.reduced : Motion.open) {
            state.open(page: page, pinned: pinned)
        }
        log.debug("open page=\(self.state.page.rawValue, privacy: .public) pinned=\(pinned)")
    }

    /// `byHover` marks the close that follows the pointer leaving: only then may
    /// coming back during the fold reopen the panel.
    func close(byHover: Bool = false) {
        openTask?.cancel()
        openTask = nil
        cancelClose()
        isDraggingFile = false
        closing = byHover && state.isOpen ? (holdRect, state.page, .now.addingTimeInterval(0.35)) : nil
        awaitsPointerExit = !byHover
        prepareWindowForChange()
        withAnimation(settings.reducesMotion ? Motion.reduced : Motion.close) {
            state.close()
        }
        log.debug("close")
    }

    func toggle() {
        state.isOpen ? close() : open(pinned: true)
    }

    func show(page: NotchPage) {
        prepareWindowForChange()
        withAnimation(settings.reducesMotion ? Motion.reduced : Motion.resize) {
            state.page = page
        }
    }

    /// The pointer entered or left the surface. Mouse-moved events over our own
    /// non-key panel are not guaranteed, so SwiftUI hover reports these edges.
    func surfaceHoverChanged() {
        track(NSEvent.mouseLocation)
    }

    // MARK: Window frame

    /// The window hugs the surface so it never swallows a click meant for the
    /// menu bar or the app below: it grows to its largest frame before a change
    /// animates, then shrinks back around the surface once the motion settles.
    func prepareWindowForChange() {
        guard let window else { return }
        shrinkTask?.cancel()
        window.ignoresMouseEvents = false
        if window.frame != state.geometry.windowFrame {
            resize(window, to: state.geometry.windowFrame)
        }
        shrinkTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            self?.fitWindowToSurface()
        }
    }

    func fitWindowToSurface() {
        guard let window else { return }
        // Room for the shadow when open; nothing extra when closed.
        let margin: CGFloat = state.isOpen ? 20 : 0
        var frame = state.surfaceRect.insetBy(dx: -margin, dy: 0)
        frame.origin.y -= margin
        frame.size.height += margin
        resize(window, to: frame)
        // A screen without notch shows nothing at rest: let its menu bar take every click.
        window.ignoresMouseEvents = !state.isOpen && state.compactContent == nil && !state.geometry.hasHardwareNotch
    }

    /// The surface stays put on screen while the window changes size, but its
    /// position inside the window moves. Lay out at once, outside any animation,
    /// so the next spring only grows the notch from its centre — never slides it.
    private func resize(_ window: NotchWindow, to frame: CGRect) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            window.setFrame(frame, display: true)
            window.contentView?.layoutSubtreeIfNeeded()
        }
    }

    // MARK: Zones

    /// Where the closed notch reacts: the visible surface, a hair wider.
    private var activationRect: CGRect {
        var rect = state.geometry.screenRect(for: state.isOpen ? state.geometry.notchSize : state.surfaceSize)
        rect.size.width = max(rect.width, state.geometry.notchSize.width)
        rect.origin.x = state.geometry.centerX - rect.width / 2
        return rect.insetBy(dx: -2, dy: 0).extendedToScreenTop(by: 4)
    }

    /// Where the open panel holds: target surface plus a margin.
    private var holdRect: CGRect {
        var rect = state.surfaceRect.insetBy(dx: -10, dy: 0)
        rect.origin.y -= 12
        rect.size.height += 12
        return rect.extendedToScreenTop(by: 4)
    }

    // MARK: Events

    private func handle(_ event: NSEvent, isLocal: Bool) {
        let point = NSEvent.mouseLocation
        switch event.type {
        case .mouseMoved:
            track(point)
        case .leftMouseDown, .rightMouseDown:
            dragChangeCount = NSPasteboard(name: .drag).changeCount
            if state.isOpen {
                if !holdRect.contains(point) { close() }
            } else if event.type == .leftMouseDown, !isSuspended, activationRect.contains(point) {
                open()
            }
        case .leftMouseDragged:
            if !isLocal { trackFileDrag(point) }
        case .leftMouseUp:
            if isDraggingFile { endFileDrag(at: point) } else { track(point) }
        default:
            break
        }
    }

    private func track(_ point: CGPoint) {
        if isDraggingFile, NSEvent.pressedMouseButtons == 0 {
            // A drag that ended outside every window: no mouse-up reaches us.
            endFileDrag(at: point)
            return
        }
        if state.isOpen {
            if holdRect.contains(point) {
                cancelClose()
                if state.isPinned { state.unpin() }
            } else if !state.isPinned {
                scheduleClose()
            }
            return
        }
        guard settings.hoverToOpen, !isSuspended else { return }
        if awaitsPointerExit {
            if !activationRect.contains(point) { awaitsPointerExit = false }
            return
        }
        if let closing, Date.now < closing.until, closing.rect.contains(point) {
            // Back on the panel while it folds: unfold again, same page, no delay.
            self.closing = nil
            open(page: closing.page)
            return
        }
        if activationRect.contains(point) {
            scheduleOpen()
        } else {
            openTask?.cancel()
            openTask = nil
        }
    }

    private func trackFileDrag(_ point: CGPoint) {
        let pasteboard = NSPasteboard(name: .drag)
        guard settings.showsShelf, pasteboard.changeCount != dragChangeCount,
              pasteboard.canReadObject(forClasses: [NSURL.self, NSImage.self], options: nil)
        else { return }
        isDraggingFile = true
        let isNear = state.geometry.dragApproachRect.contains(point) || (state.isOpen && holdRect.contains(point))
        if isNear {
            cancelClose()
            if !state.isReceivingDrag {
                prepareWindowForChange()
                withAnimation(settings.reducesMotion ? Motion.reduced : Motion.open) {
                    state.beginReceivingDrag()
                }
            }
        } else if state.isReceivingDrag {
            scheduleClose()
        }
    }

    private func endFileDrag(at point: CGPoint) {
        isDraggingFile = false
        state.endReceivingDrag()
        if state.isOpen, !holdRect.contains(point) { scheduleClose() }
    }

    private func scheduleOpen() {
        guard openTask == nil else { return }
        let delay = isMenuBarHidden ? Self.fullScreenIntentionDelay : Self.intentionDelay
        openTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.openTask = nil
            if self.activationRect.contains(NSEvent.mouseLocation) { self.open() }
        }
    }

    private func scheduleClose() {
        guard closeTask == nil else { return }
        let delay = settings.closeDelay
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.closeTask = nil
            let pointer = NSEvent.mouseLocation
            // Still pressing (dragging a slider or a file out): wait for the next move.
            guard !self.holdRect.contains(pointer), NSEvent.pressedMouseButtons == 0 else { return }
            self.close(byHover: true)
        }
    }

    /// True when the menu bar is auto-hidden on our screen (full-screen space).
    private var isMenuBarHidden: Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame == state.geometry.screenFrame }) else { return false }
        return screen.visibleFrame.maxY >= screen.frame.maxY
    }

    private func cancelClose() {
        closeTask?.cancel()
        closeTask = nil
    }
}

private extension CGRect {
    func extendedToScreenTop(by amount: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY, width: width, height: height + amount)
    }
}
