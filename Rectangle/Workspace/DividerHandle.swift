import AppKit

/// A short, non-activating hit area in the gap. The decorative glass overlay
/// is always click-through. Only this grip takes ownership of a pointer drag.
final class DividerHandle {
    private final class Grip: NSView {
        weak var owner: DividerHandle?
        var stacked = false
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: stacked ? .resizeUpDown : .resizeLeftRight)
        }
        override func mouseDown(with event: NSEvent) { owner?.begin(event) }
        override func mouseDragged(with event: NSEvent) { owner?.move(event, final: false) }
        override func mouseUp(with event: NSEvent) { owner?.move(event, final: true) }
        override func draw(_ dirtyRect: NSRect) {
            guard owner?.origin == nil else { return }
            let size = stacked ? CGSize(width: 40, height: 4) : CGSize(width: 4, height: 40)
            let rect = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                              width: size.width, height: size.height)
            NSColor.black.withAlphaComponent(0.32).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: -1, dy: -1), xRadius: 3, yRadius: 3).fill()
            NSColor.white.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
        }
    }

    private let grip = Grip()
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private var monitor: PassiveEventMonitor?
    private var pair: SharedDivider?
    private var drag: SharedDividerDrag?
    private var origin: CGPoint?
    private var expiry: Timer?
    private let glass: GlassJoinSession

    init(glass: GlassJoinSession) {
        self.glass = glass
        panel.isOpaque = false
        panel.backgroundColor = NSColor.white.withAlphaComponent(0.02)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.acceptsMouseMovedEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.contentView = grip
        grip.owner = self
        monitor = PassiveEventMonitor(mask: [.mouseMoved, .flagsChanged]) { [weak self] event in
            guard let self, self.origin == nil, NSEvent.pressedMouseButtons == 0 else { return }
            self.hover(NSEvent.mouseLocation.screenFlipped, option: event.modifierFlags.contains(.option))
        }
        monitor?.start()
    }

    deinit {
        expiry?.invalidate()
        panel.orderOut(nil)
        drag?.cancel()
    }

    func cancel() {
        drag?.cancel()
        drag = nil
        origin = nil
        dismiss()
    }

    func owns(_ event: NSEvent) -> Bool {
        if event.type == .keyDown {
            if event.keyCode == 53 { cancel() }
            return false
        }
        if origin != nil || (panel.isVisible && event.windowNumber == panel.windowNumber) { return true }
        if event.type == .leftMouseDown { cancel() }
        return false
    }

    private func dismiss() {
        pair = nil
        expiry?.invalidate()
        expiry = nil
        if panel.isVisible { panel.orderOut(nil) }
    }

    private func hit(_ point: CGPoint, refresh: Bool) -> SharedDivider? {
        guard !ApplicationToggle.shortcutsDisabled,
              UserDefaults.standard.object(forKey: SharedDivider.preference) as? Bool != false,
              let screen = NSScreen.screens.first(where: { $0.frame.screenFlipped.contains(point) })
        else { return nil }
        let windows = WindowUtil.getWindowList(forceRefresh: refresh)
        guard let divider = SharedDivider.handle(at: point, windows: windows, screen: screen.frame.screenFlipped),
              SharedDividerDrag.allowed(divider), (!refresh || !MissionControl.isActive) else { return nil }
        return divider
    }

    func hover(_ point: CGPoint, option: Bool) {
        guard !option, let divider = hit(point, refresh: false), let gutter = divider.gutter else {
            if pair != nil { dismiss() }
            return
        }
        pair = divider
        let stacked = divider.stacked
        var rect = gutter
        if stacked {
            rect.size.width = min(54, gutter.width)
            rect.origin.x = max(gutter.minX, min(gutter.maxX - rect.width, point.x - rect.width / 2))
        } else {
            rect.size.height = min(54, gutter.height)
            rect.origin.y = max(gutter.minY, min(gutter.maxY - rect.height, point.y - rect.height / 2))
        }
        grip.stacked = stacked
        panel.setFrame(rect.screenFlipped, display: true)
        panel.invalidateCursorRects(for: grip)
        grip.needsDisplay = true
        if !panel.isVisible { panel.orderFrontRegardless() }
        if expiry == nil {
            // A stationary pointer can outlive a moved, hidden or closed window.
            expiry = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                self?.hover(NSEvent.mouseLocation.screenFlipped, option: NSEvent.modifierFlags.contains(.option))
            }
        }
    }

    private func begin(_ event: NSEvent) {
        let point = panel.convertPoint(toScreen: event.locationInWindow).screenFlipped
        guard !event.modifierFlags.contains(.option), let pair,
              let fresh = hit(point, refresh: true), fresh.stacked == pair.stacked,
              fresh.members.map({ $0.info.id }) == pair.members.map({ $0.info.id }) else { dismiss(); return }
        expiry?.invalidate()
        expiry = nil
        drag?.cancel()
        glass.cancel()
        WindowAnimator.shared.finishForNewDrag()
        origin = point
        self.pair = fresh
        drag = SharedDividerDrag(pair: fresh, readFrame: WindowUtil.getWindowFrame,
                                 lookup: SharedDividerDrag.resolve, snapshot: { WindowUtil.snapshot(ids: $0) })
        drag?.onFrames = { [weak glass] frames in glass?.divider(frames) }
        drag?.onSettled = { [weak glass] in glass?.group.refreshLayout() }
        drag?.beginHandle()
        // Keep the panel receiving mouse events, but draw just one grip.
        grip.needsDisplay = true
    }

    private func move(_ event: NSEvent, final: Bool) {
        guard let origin, let pair, let drag else { return }
        let point = panel.convertPoint(toScreen: event.locationInWindow).screenFlipped
        let delta = pair.stacked ? point.y - origin.y : point.x - origin.x
        if final {
            drag.finish(shift: delta)
            self.origin = nil
            dismiss()
        } else {
            glass.moveGrip(to: point, stacked: pair.stacked)
            drag.drag(shift: delta)
        }
    }
}
