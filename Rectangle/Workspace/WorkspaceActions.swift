import AppKit

enum FreeSpace {
    // Only complete cuts at obstacle edges can produce a maximal empty rectangle.
    static func best(in bounds: CGRect, obstacles: [CGRect], minimum: CGSize, right: Bool) -> CGRect? {
        let blocks = obstacles.map { $0.intersection(bounds) }.filter { !$0.isEmpty }
        let xs = Set([bounds.minX, bounds.maxX] + blocks.flatMap { [$0.minX, $0.maxX] }).sorted()
        var best: CGRect?
        var size: CGFloat = 0
        for left in xs {
            for end in xs where end - left >= max(80, minimum.width) {
                if right ? end != bounds.maxX : left != bounds.minX { continue }
                let spans = blocks.filter { $0.minX < end && $0.maxX > left }.sorted { $0.minY < $1.minY }
                var y = bounds.minY
                for block in spans + [CGRect(x: left, y: bounds.maxY, width: 1, height: 0)] {
                    let h = block.minY - y
                    if h >= max(60, minimum.height), h * (end - left) > size {
                        best = CGRect(x: left, y: y, width: end - left, height: h)
                        size = h * (end - left)
                    }
                    y = max(y, block.maxY)
                }
            }
        }
        return best
    }
}

final class WorkspaceActions {
    unowned let model: LayoutCoordinator
    lazy var gesture = DirectionalGesture(self)
    var lastAction: (UUID, AccessibilityElement, Double, Int, CGRect)?
    var group = [UUID]()
    var reflow: DispatchWorkItem?
    var additional: (String) -> Void = { _ in }
    var items: [(String, String)] {
        [
            ("quick", localizedUI("Ações rápidas", "Quick actions")),
            ("pair", localizedUI("Dividir duas", "Split two")),
            ("trio", localizedUI("Uma grande e duas pequenas", "Large and two small")),
            ("fillL", localizedUI("Preencher à esquerda", "Fill left")),
            ("fillR", localizedUI("Preencher à direita", "Fill right")),
            ("fillTL", localizedUI("Preencher ↖", "Fill ↖")), ("fillTR", localizedUI("Preencher ↗", "Fill ↗")),
            ("fillBL", localizedUI("Preencher ↙", "Fill ↙")), ("fillBR", localizedUI("Preencher ↘", "Fill ↘")),
            ("edge", localizedUI("Expor margem", "Reveal desktop edge")),
            ("stepL", "←"), ("stepR", "→"), ("stepU", "↑"), ("stepD", "↓"),
            ("stepW", "↔ +"), ("stepN", "↔ −"), ("stepH", "↕ +"), ("stepS", "↕ −"),
        ]
    }
    init(_ model: LayoutCoordinator) {
        self.model = model
        model.extraMenu = items
        model.extraKeys = items.map(\.0)
        model.onExtension = { [weak self] in self?.perform($0) }
        model.onChange = { [weak self] in self?.gesture.configure() }
        model.onWindowEvent = { [weak self] name in self?.windowEvent(name) }
        gesture.configure()
    }
    func windowEvent(_ name: String) {
        guard UserDefaults.standard.bool(forKey: "windows.retile"), group.count > 1,
            [kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification].contains(name)
        else { return }
        reflow?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self, !self.model.applying, !self.model.transitioning, !self.model.paused else { return }
            self.model.scan { items in
                let rest = items.filter { self.group.contains($0.id) }
                guard rest.count < self.group.count, let r = rest.first, let s = self.model.topology.containing(r.rect)
                else { return }
                self.split(rest, s)
            }
        }
        reflow = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: task)
    }
    func perform(_ key: String) {
        if key == "quick" {
            model.menu(quick: true).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        } else if let action = model.desks.first(where: { $0.id.uuidString == key }),
            let e = AccessibilityElement.getFocusedWindowElement()
        {
            run(action, e)
        } else if items.contains(where: { $0.0 == key }) {
            guard let e = AccessibilityElement.getFocusedWindowElement() else { return }
            if key.hasPrefix("step") {
                step(key, e)
                return
            }
            let t = ScreenTopologyService.current()
            let stamp = model.epoch.current
            model.scan { [weak self] windows in
                guard let self, stamp == self.model.epoch.current, let s = t.containing(e.frame) else { return }
                let onScreen = windows.filter { t.containing($0.rect) == s }
                guard let front = onScreen.first(where: { self.model.inventory.elements[$0.id] == e }) else { return }
                let rest = onScreen.filter { $0.id != front.id }
                if key == "pair" || key == "trio" {
                    let n = key == "pair" ? 2 : 3
                    guard onScreen.count >= n else {
                        NSSound.beep()
                        return
                    }
                    self.split([front] + rest.prefix(n - 1), s)
                } else if key == "edge" {
                    let area = s.area.insetBy(dx: 0, dy: 0)
                    self.batch(
                        onScreen.map { w in
                            var r = w.rect
                            r.size.width = min(r.width, area.width - 64)
                            r.origin.x = max(area.minX + 64, min(r.minX, area.maxX - r.width))
                            return (w, r)
                        }, s)
                } else {
                    var area = s.area
                    if key.count == 6 {
                        area.size.height /= 2
                        if key.contains("B") { area.origin.y += area.height }
                    }
                    if let rect = FreeSpace.best(
                        in: area, obstacles: rest.map(\.rect), minimum: front.minimum, right: key.hasSuffix("R"))
                    {
                        self.batch([(front, rect)], s)
                    } else {
                        self.model.summary = localizedUI("Sem área livre suficiente", "Insufficient free space")
                        NSSound.beep()
                    }
                }
            }
        } else {
            additional(key)
        }
    }
    func split(_ windows: [LiveWindow], _ s: Monitor) {
        group = windows.map(\.id)
        let actions: [WindowAction] =
            windows.count == 1
            ? [.maximize] : windows.count == 2 ? [.leftHalf, .rightHalf] : [.leftHalf, .topRight, .bottomRight]
        let frames = zip(windows, actions).compactMap { w, a -> (LiveWindow, CGRect)? in
            guard let rect = Self.rect(a, w.rect, s) else { return nil }
            return (w, rect)
        }
        batch(frames, s)
    }
    static func rect(_ a: WindowAction, _ source: CGRect, _ s: Monitor) -> CGRect? {
        let p = RectCalculationParameters(
            window: Window(id: nil, rect: source.screenFlipped), visibleFrameOfScreen: s.area.screenFlipped, action: a,
            lastAction: nil)
        guard let r = WindowCalculationFactory.calculationsByAction[a]?.calculateRect(p).rect, !r.isNull else {
            return nil
        }
        return r.screenFlipped
    }
    func batch(_ changes: [(LiveWindow, CGRect)], _ s: Monitor) {
        var d = Desk(name: "Batch")
        for (w, r) in changes {
            let slot = Slot(bundle: w.bundle, app: w.app, target: s.id, frame: .capture(r, in: s.area), order: w.order)
            model.affinity[slot.id] = w.id
            d.slots.append(slot)
        }
        model.apply(d, strict: true)
    }
    func step(_ key: String, _ e: AccessibilityElement) {
        let n = CGFloat(max(UserDefaults.standard.integer(forKey: "windows.step"), 1))
        var r = e.frame
        switch key {
        case "stepL": r.origin.x -= n
        case "stepR": r.origin.x += n
        case "stepU": r.origin.y -= n
        case "stepD": r.origin.y += n
        case "stepW": r.size.width += n
        case "stepN": r.size.width = max(60, r.width - n)
        case "stepH": r.size.height += n
        default: r.size.height = max(60, r.height - n)
        }
        move(e, r)
    }
    func move(_ e: AccessibilityElement, _ r: CGRect) {
        guard !r.isNull, let s = ScreenTopologyService.current().containing(r) else { return }
        let slot = Slot(bundle: e.bundleIdentifier ?? "*", app: "", target: s.id, frame: .capture(r, in: s.area))
        model.apply(Desk(name: "Move", slots: [slot]), target: e)
    }
    func run(_ d: Desk, _ target: AccessibilityElement) {
        let now = ProcessInfo.processInfo.systemUptime
        let steps = [d.id.uuidString] + (d.sequence ?? [])
        var index = 0
        var origin = target.frame
        if let last = lastAction, last.0 == d.id, last.1 == target, now - last.2 < 2 {
            index = (last.3 + 1) % steps.count
            origin = last.4
        }
        lastAction = (d.id, target, now, index, origin)
        let step = steps[index]
        if step == "restore" { move(target, origin) } else { execute(step, target) }
    }
    func execute(_ key: String, _ element: AccessibilityElement) {
        if let desk = model.desks.first(where: { $0.id.uuidString == key }) {
            model.apply(desk, target: desk.action == true ? element : nil)
        } else if let action = WindowAction.active.first(where: { $0.name == key }) {
            NotificationCenter.default.post(
                name: action.notificationName,
                object: ExecutionParameters(action, windowElement: element, preservesFocus: true))
        }
    }
    static func grid(_ cols: Int, _ rows: Int) -> [Desk] {
        (0..<(cols * rows)).map { n in
            let w = 100 / CGFloat(cols)
            let h = 100 / CGFloat(rows)
            let frame = FrameSpec(x: CGFloat(n % cols) * w, y: CGFloat(n / cols) * h, w: w, h: h)
            return Desk(
                name: "\(cols)×\(rows) · \(n+1)", icon: "square.dashed",
                slots: [Slot(bundle: "*", app: "*", target: "current", frame: frame)], action: true, zone: true)
        }
    }
}
