import AppKit

/// Preview only after a real move. Nothing is written until a connected
/// preview is released and the complete set has been validated again.
final class GlassJoinSession {
    private let worker = DispatchQueue(label: "local.janelinhas.glass", qos: .userInteractive)
    let group = GlassGroup()
    private let epoch = OperationEpoch()
    private lazy var overlay = GlassOverlay()
    private var preview: GlassJoin?
    private var approachStart: TimeInterval?
    private var approachTimer: Timer?
    private var inventory: [WindowInfo]?
    private var active = false
    private var display: (bounds: CGRect, area: CGRect)?

    private var enabled: Bool {
        UserDefaults.standard.object(forKey: GlassJoin.preference) as? Bool != false &&
            !ApplicationToggle.shortcutsDisabled
    }

    func reset() {
        group.stop()
        cancel()
    }

    func cancel() {
        epoch.invalidate()
        stopApproach()
        inventory = nil
        display = nil
        preview = nil
        if active { overlay.hide() }
        active = false
    }

    func moveGrip(to point: CGPoint, stacked: Bool) {
        if active { overlay.moveGrip(to: point, stacked: stacked) }
    }

    func divider(_ frames: [CGRect]) {
        stopApproach()
        guard enabled, !frames.isEmpty else {
            if active { overlay.hide(after: 0.24) }
            return
        }
        active = true
        overlay.show(frames, handle: NSEvent.mouseLocation.screenFlipped)
    }

    private func stopApproach() {
        approachTimer?.invalidate()
        approachTimer = nil
        approachStart = nil
    }

    private func drawPreview() {
        guard let preview else { stopApproach(); return }
        let fitted = preview.usesFittedPreview ? preview.destinations() : nil
        let frames = fitted ?? preview.members.map { $0.frame.intersection(preview.screen) }
        let elapsed = approachStart.map { CACurrentMediaTime() - $0 } ?? GlassJoin.approachDuration
        if elapsed >= GlassJoin.approachDuration { stopApproach() }
        overlay.show(preview.approachFrames(frames, elapsed: elapsed), vertical: preview.vertical)
    }

    private func allowed(_ info: WindowInfo) -> Bool {
        guard info.pid != getpid(), let app = NSRunningApplication(processIdentifier: info.pid),
              app.activationPolicy == .regular, !app.isHidden, let id = app.bundleIdentifier,
              Defaults.disabledApps.typedValue?.contains(id) != true else { return false }
        return AppControlAccess.mayControl(bundleIdentifier: id)
    }

    private func candidate(id: CGWindowID, frame: CGRect, windows: [WindowInfo], pointer: CGPoint?) -> GlassJoin? {
        guard let window = windows.first(where: { $0.id == id && $0.isOnScreen }) else { return nil }
        let screens = NSScreen.screens
        let point = pointer ?? frame.centerPoint
        if display?.bounds.contains(point) != true {
            let selected = screens.first { $0.frame.screenFlipped.contains(point) }
                ?? screens.max { lhs, rhs in
                    let l = lhs.frame.screenFlipped.intersection(frame)
                    let r = rhs.frame.screenFlipped.intersection(frame)
                    return l.width * l.height < r.width * r.height
                }
            guard let screen = selected else { return nil }
            let area = screen.adjustedVisibleFrame().intersection(screen.visibleFrame)
            display = (screen.frame.screenFlipped, (area.isEmpty ? screen.visibleFrame : area).screenFlipped)
        }
        guard let display else { return nil }
        let moving = WindowInfo(id: id, level: window.level, frame: frame, pid: window.pid,
                                processName: nil, alpha: window.alpha)
        // Ignore windows primarily on a different monitor, even if a strip
        // crosses the boundary into the destination display.
        let local = windows.filter { info in
            if display.bounds.contains(info.frame) { return true }
            let part = display.bounds.intersection(info.frame)
            guard !part.isEmpty else { return false }
            return !screens.contains {
                let other = $0.frame.screenFlipped.intersection(info.frame)
                return other.width * other.height > part.width * part.height
            }
        }
        return GlassJoin.nearest(moving: moving, windows: local, screen: display.area, pointer: pointer)
    }

    func track(_ id: CGWindowID?, frame: CGRect?, initial: CGRect?, bypass: Bool, pointer: CGPoint? = nil) {
        guard enabled, !bypass, let id, let frame, let initial,
              hypot(frame.minX - initial.minX, frame.minY - initial.minY) > 10 else {
            if preview != nil { cancel() }
            return
        }
        if inventory == nil { inventory = WindowUtil.getWindowList(forceRefresh: true) }
        guard let next = candidate(id: id, frame: frame, windows: inventory ?? [], pointer: pointer),
              preview?.members.map(\.id) == next.members.map(\.id) || next.members.allSatisfy(allowed)
        else {
            stopApproach()
            if preview != nil { overlay.hide(after: 0.04) }
            preview = nil
            return
        }
        if next.connected, preview?.connected != true, Defaults.hapticFeedbackOnSnap.userEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        let sameSeam = preview?.members.map(\.id) == next.members.map(\.id) &&
            preview?.vertical == next.vertical && preview?.before == next.before
        if sameSeam, next.usesFittedPreview, preview?.usesFittedPreview == true,
           preview?.destinations() == next.destinations() {
            // The timer already draws this split. Only refresh the release
            // geometry when another drag event lands in the same slot.
            preview = next
            return
        }
        // Ordinary approaches follow the physical gap. Replay the missing
        // motion only when the pointer jumped into contact or a fitted slot.
        if !sameSeam || !next.connected { stopApproach() }
        if next.connected && (!sameSeam || (next.usesFittedPreview && preview?.connected != true)),
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            approachStart = CACurrentMediaTime()
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                self.drawPreview()
            }
            approachTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        preview = next
        active = true
        drawPreview()
    }

    func release(pointer: CGPoint? = nil) -> Bool {
        guard enabled, let preview, preview.connected else { cancel(); return false }
        let windows = WindowUtil.getWindowList(forceRefresh: true)
        guard let frame = windows.first(where: { $0.id == preview.moving.id })?.frame,
              let plan = candidate(id: preview.moving.id, frame: frame, windows: windows, pointer: pointer),
              plan.connected, plan.vertical == preview.vertical, plan.before == preview.before,
              plan.members.map(\.id) == preview.members.map(\.id), plan.members.allSatisfy(allowed)
        else { cancel(); return false }
        let started = approachStart
        stopApproach()
        self.preview = nil
        inventory = nil
        let ticket = epoch.current
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        worker.async { [weak self] in self?.settle(plan, ticket: ticket, animate: animate, approach: started) }
        return true
    }

    private func settle(_ plan: GlassJoin, ticket: UInt64, animate: Bool, approach: TimeInterval?) {
        let members = plan.members
        var elements = [AccessibilityElement]()
        var minimums = [CGWindowID: CGSize]()
        var finished = false
        defer {
            let success = finished
            let joined = elements
            DispatchQueue.main.async { [weak self] in
                guard let self, self.epoch.current == ticket else { return }
                self.overlay.hide(after: success ? 0.65 : 0.04)
                if success {
                    self.group.follow(joined)
                    for info in members {
                        AppDelegate.windowHistory.lastRectangleActions.removeValue(forKey: info.id)
                        AppDelegate.windowHistory.restoreRects[info.id] = info.frame
                    }
                }
            }
        }
        for info in members {
            guard epoch.current == ticket,
                  let element = SharedDividerDrag.resolve(info, near: info.frame) else { return }
            elements.append(element)
            minimums[info.id] = element.minimumSize
        }
        guard var targets = plan.destinations(minimums: minimums),
              zip(elements, members).allSatisfy({ $0.frame.isNear($1.frame) }) else { return }
        let start = CACurrentMediaTime()
        var last = members.map(\.frame)
        while epoch.current == ticket {
            let now = CACurrentMediaTime()
            let elapsed = now - start
            let done = !animate || elapsed >= 0.5
            let p = done ? 1 : GlassJoin.progress(elapsed)
            for i in members.indices {
                guard epoch.current == ticket else { return }
                let rect = done ? targets[i] : GlassJoin.interpolate(members[i].frame, targets[i], p, screen: plan.screen)
                // AppKit can clamp a spring sample at the display edge. For
                // the final write compare against the accepted frame.
                let previous = done ? elements[i].frame : last[i]
                if previous != rect && previous.isValidWindowFrame {
                    elements[i].setImmediateFrame(rect, from: previous,
                        sizeFirst: rect.width < previous.width || rect.height < previous.height)
                }
                last[i] = rect
            }
            if done {
                // AppKit may ignore a resize from wider than the monitor
                // straight to full width. Retry from inside the usable area.
                for i in members.indices where epoch.current == ticket {
                    let frame = elements[i].frame
                    guard frame.isValidWindowFrame,
                          frame.width > plan.screen.width || frame.height > plan.screen.height else { continue }
                    var size = targets[i].size
                    let minimum = minimums[members[i].id] ?? .zero
                    if frame.width > plan.screen.width {
                        size.width = max(120, minimum.width, floor(size.width * 0.9))
                    }
                    if frame.height > plan.screen.height {
                        size.height = max(80, minimum.height, floor(size.height * 0.9))
                    }
                    elements[i].setImmediateFrame(CGRect(origin: targets[i].origin, size: size),
                                                  from: frame, sizeFirst: true)
                    if epoch.current == ticket {
                        elements[i].setImmediateFrame(targets[i], from: elements[i].frame, sizeFirst: false)
                    }
                }
                // An off-screen refusal is not evidence of a minimum size.
                // Position before resizing, then re-anchor the accepted size.
                for i in members.indices where epoch.current == ticket {
                    let window = elements[i]
                    guard let retry = plan.retryInsideDisplay(targets[i], actual: window.frame) else { continue }
                    window.setFrame(retry, adjustSizeFirst: false)
                    guard epoch.current == ticket else { return }
                    window.setImmediateFrame(targets[i], from: window.frame, sizeFirst: true)
                }
                // A client on either side may reveal its minimum only after
                // the first write. Give the remaining space to its neighbors.
                var actual = elements.map(\.frame)
                for _ in members.indices {
                    guard let fitted = plan.refit(targets, actual: actual, minimums: minimums)
                        ?? plan.fitRefusedSizes(targets, actual: actual, minimums: &minimums),
                          fitted != targets else { break }
                    targets = fitted
                    for i in members.indices where epoch.current == ticket && actual[i] != fitted[i] {
                        elements[i].setImmediateFrame(fitted[i], from: actual[i], sizeFirst: true)
                    }
                    actual = elements.map(\.frame)
                }
                last = actual
                if !zip(actual, targets).allSatisfy({ plan.screen.contains($0) && $0.isNear($1, tolerance: 3) }) {
                    for i in members.indices where epoch.current == ticket && actual[i].isValidWindowFrame {
                        elements[i].setImmediateFrame(members[i].frame, from: actual[i], sizeFirst: true)
                    }
                    return
                }
                finished = true
            }
            // A quick release continues the same fusion while AX starts
            // resizing. Do not revert to overlapping off-screen outlines.
            let drawing = plan.usesFittedPreview && !done ? targets : last
            DispatchQueue.main.async { [weak self] in
                guard let self, self.epoch.current == ticket else { return }
                let elapsed = animate && !done ? approach.map { CACurrentMediaTime() - $0 } : nil
                self.overlay.show(elapsed.map { plan.approachFrames(drawing, elapsed: $0) } ?? drawing,
                                  vertical: plan.vertical)
            }
            if done { break }
            // Slow clients skip samples instead of queuing obsolete AX writes.
            let delay = 1.0 / 60 - (CACurrentMediaTime() - now)
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        }
    }
}
