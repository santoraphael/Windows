import AppKit

final class DirectionalGesture {
    unowned let actions: WorkspaceActions
    private let ud = UserDefaults.standard
    private var monitor: PassiveEventMonitor?
    private var motion: PassiveEventMonitor?
    private var window: AccessibilityElement?
    private var original = CGRect.zero
    private var anchor = CGPoint.zero
    private var target: String?
    private var free: CGRect?
    private var mode = ""
    private var last = CGPoint.zero
    private var panel: NSPanel?
    private var zone: Desk?
    private var screens = Topology(screens: [])
    private var key: NSEvent.ModifierFlags = [.control, .command]
    static let sectors = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
    static let presets: [WindowAction] = [
        .rightHalf, .bottomRight, .bottomHalf, .bottomLeft, .leftHalf, .topLeft, .topHalf, .topRight,
    ]
    static let long: [WindowAction] = [
        .lastTwoThirds, .bottomRight, .bottomHalf, .bottomLeft, .firstTwoThirds, .topLeft, .maximize, .topRight,
    ]
    static func sector(_ dx: CGFloat, _ dy: CGFloat) -> Int { (Int((atan2(dy, dx) * 4 / .pi).rounded()) + 8) % 8 }
    init(_ actions: WorkspaceActions) { self.actions = actions }
    func configure() {
        cancel()
        monitor?.stop()
        monitor = nil
        guard ud.bool(forKey: "windows.gesture") else { return }
        let flags = ud.integer(forKey: "windows.gestureFlags")
        key = ![0x140000, 0x100000, 0x40000].contains(flags) ? [.command, .control] : .init(rawValue: UInt(flags))
        let mask: NSEvent.EventTypeMask =
            ud.bool(forKey: "windows.middle") ? [.otherMouseDown, .otherMouseUp] : [.flagsChanged]
        monitor = PassiveEventMonitor(mask: mask) { [weak self] event in self?.handle(event) }
        monitor?.start()
    }
    func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.shift, .option, .control, .command])
        if event.type != .flagsChanged && event.buttonNumber != 2 { return }
        let held = event.type == .otherMouseDown || (event.type == .flagsChanged && flags.isSuperset(of: key))
        if !held {
            guard let window else { return }
            let frame = free
            let step = target
            cancel()
            if let frame { actions.move(window, frame) } else if let step { actions.execute(step, window) }
            return
        }
        guard window == nil, !ApplicationToggle.shortcutsDisabled, !actions.model.suspended,
            !actions.model.transitioning,
            !MissionControl.isActive, AXIsProcessTrusted()
        else { return }
        anchor = NSEvent.mouseLocation.screenFlipped
        guard let w = AccessibilityElement.getWindowElementUnderCursor(at: anchor), w.isStandardWindow == true,
            w.isFullScreen != true, w.isMinimized != true, w.pid != getpid(),
            w.axElement.getValue(.modal) as? Bool != true,
            !((Defaults.disabledApps.typedValue ?? []).contains(w.bundleIdentifier ?? ""))
        else { return }
        window = w
        original = w.frame
        guard !original.isNull else {
            cancel()
            return
        }
        last = anchor
        screens = ScreenTopologyService.current()
        mode = flags.contains(.shift) ? "resize" : flags.contains(.option) ? "move" : "throw"
        motion = PassiveEventMonitor(mask: [.mouseMoved, .otherMouseDragged, .keyDown, .leftMouseDown, .rightMouseDown])
        { [weak self] e in
            if e.type == .keyDown {
                if e.keyCode == 53 { self?.cancel() }
                return
            }
            if e.type == .leftMouseDown || e.type == .rightMouseDown {
                self?.cancel()
                return
            }
            self?.track(NSEvent.mouseLocation.screenFlipped)
        }
        motion?.start()
    }
    func track(_ point: CGPoint) {
        guard window != nil, hypot(point.x - last.x, point.y - last.y) >= 3 else { return }
        last = point
        let dx = point.x - anchor.x
        let dy = point.y - anchor.y
        let distance = hypot(dx, dy)
        if mode != "throw" {
            var r = original
            if mode == "move" {
                r = r.offsetBy(dx: dx, dy: dy)
            } else {
                let left = anchor.x < r.midX
                let top = anchor.y < r.midY
                let width = max(80, r.width + (left ? -dx : dx))
                let height = max(60, r.height + (top ? -dy : dy))
                if left { r.origin.x = r.maxX - width }
                if top { r.origin.y = r.maxY - height }
                r.size = CGSize(width: width, height: height)
            }
            free = r
            preview(r, mode)
            return
        }
        let threshold = max(8, ud.double(forKey: "windows.distance"))
        guard distance >= threshold, let s = screens.containing(original) else {
            target = nil
            hide()
            return
        }
        let i = Self.sector(dx, dy)
        let longer = distance >= max(threshold + 10, ud.double(forKey: "windows.long"))
        let defaults = longer ? Self.long : Self.presets
        let name = ud.string(forKey: "windows.map.\(longer).\(i)") ?? defaults[i].name
        guard name != target else { return }
        target = name
        if ud.bool(forKey: "windows.quickGesture") { return }
        if let desk = actions.model.desks.first(where: { $0.id.uuidString == name }), let slot = desk.slots.first {
            let display = screens.target(slot.target, from: original) ?? s
            preview(slot.resolved(display).frame(in: display.area, original: original), desk.name)
        } else if let a = WindowAction.active.first(where: { $0.name == name }),
            let r = WorkspaceActions.rect(a, original, s)
        {
            preview(r, a.displayName ?? name)
        } else {
            target = nil
            hide()
        }
    }
    func cancel() {
        motion?.stop()
        motion = nil
        window = nil
        free = nil
        target = nil
        zone = nil
        hide()
    }
    func hide() { panel?.orderOut(nil) }
    private func preview(_ rect: CGRect, _ name: String) {
        if panel == nil {
            let p = NSPanel(
                contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.ignoresMouseEvents = true
            p.level = .floating
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.contentView = NSHostingViewForPreview()
            panel = p
        }
        (panel?.contentView as? NSHostingViewForPreview)?.label.stringValue = name
        panel?.setFrame(rect.screenFlipped, display: true)
        panel?.orderFrontRegardless()
    }

    // Called by the existing drag recognizer only after it verified a window move.
    func drag(_ e: NSEvent, _ element: AccessibilityElement?, release: Bool) -> Bool {
        guard ud.bool(forKey: "windows.zones"), e.modifierFlags.contains(.shift), let element,
            let location = e.cgEvent?.location
        else {
            if zone != nil { cancel() }
            return false
        }
        let t = actions.model.topology
        guard let screen = t.screens.first(where: { $0.area.contains(location) }) else {
            cancel()
            return false
        }
        for d in actions.model.desks where d.action == true && d.zone == true {
            guard let slot = d.slots.first else { continue }
            let current = slot.target == "current"
            let display = current ? screen : t.target(slot.target, from: element.frame)
            guard display == screen else { continue }
            let r = slot.resolved(screen).frame(in: screen.area, original: element.frame)
            if r.contains(location) {
                if release {
                    cancel()
                    var resolved = d
                    resolved.slots[0].target = screen.id
                    actions.model.apply(resolved, target: element)
                } else if zone?.id != d.id {
                    zone = d
                    preview(r, d.name)
                }
                return true
            }
        }
        cancel()
        return false
    }
}

private final class NSHostingViewForPreview: NSView {
    let label = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.borderColor = NSColor.controlAccentColor.cgColor
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor
        layer?.borderWidth = 3
        layer?.cornerRadius = 12
        label.font = .boldSystemFont(ofSize: 16)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { nil }
}
