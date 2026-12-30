import AppKit

/// Track the last glass group. Closing or detaching a tile releases its
/// space. A Dock operation keeps all the original slots intact.
final class GlassGroup {
    static let preference = "windows.glassMinimize"
    private var observers = [AXObserver]()
    private var elements = [AccessibilityElement]()
    private var folded = false
    private var layout = [CGRect]()
    private var termination: NSObjectProtocol?
    private var checkClosed: Timer?
    private let reflow = OperationEpoch()
    private let worker = DispatchQueue(label: "local.janelinhas.reflow", qos: .userInteractive)
    private var ids = [CGWindowID]()
    private struct Press {
        let source: Int
        let button: CGRect
        let frames: [CGRect]
    }
    private var press: Press?
    private var generation = 0

    func stop() {
        generation += 1
        press = nil
        reflow.invalidate()
        checkClosed?.invalidate()
        checkClosed = nil
        layout.removeAll()
        if let termination { NSWorkspace.shared.notificationCenter.removeObserver(termination) }
        termination = nil
        ids.removeAll()
        for observer in observers {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observers.removeAll()
        elements.removeAll()
        folded = false
    }

    deinit { stop() }

    func follow(_ windows: [AccessibilityElement]) {
        stop()
        let frames = windows.map(\.frame)
        let numbers = windows.compactMap(\.windowId)
        guard Self.intact(frames), Set(numbers).count == windows.count else { return }
        elements = windows
        ids = numbers
        layout = frames
        let pids = windows.map(\.pid)
        // Some background apps keep the NSWindow alive after closing it
        // and never deliver AXUIElementDestroyed. Confirm the window left
        // both WindowServer and the app's AX window list before filling.
        checkClosed = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            guard let self, !self.folded, self.joining, NSEvent.pressedMouseButtons == 0,
                  !self.ids.isEmpty else { return }
            let visible = WindowUtil.snapshot(ids: self.ids)
            let missing = self.ids.indices.filter { i in
                !visible.contains(where: { $0.id == self.ids[i] && $0.isOnScreen })
            }
            guard missing.count == 1, let i = missing.first, let pid = pids[i],
                  let app = NSRunningApplication(processIdentifier: pid), !app.isHidden,
                  self.elements[i].isMinimized != true else { return }
            let owner = AccessibilityElement(pid)
            owner.setMessagingTimeout(0.1)
            guard let current = owner.windowElements, !current.contains(where: {
                $0.windowId == self.ids[i] || CFEqual($0.axElement, self.elements[i].axElement)
            }) else { return }
            self.remove(at: i)
        }
        checkClosed?.tolerance = 0.08
        termination = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let index = pids.firstIndex(of: app.processIdentifier) else { return }
            self?.remove(at: index)
        }
        for window in windows {
            var token: AXObserver?
            let callback: AXObserverCallback = { observer, source, name, context in
                guard let context else { return }
                let group = Unmanaged<GlassGroup>.fromOpaque(context).takeUnretainedValue()
                if name as String == kAXUIElementDestroyedNotification,
                   let index = group.observers.firstIndex(where: { $0 === observer }) {
                    // The destroyed AX object may already be invalid.
                    let stamp = group.reflow.current
                    DispatchQueue.main.async { [weak group] in
                        guard let group, group.reflow.current == stamp else { return }
                        group.remove(at: index)
                    }
                } else {
                    group.changed(source, name: name as String)
                }
            }
            guard let pid = window.pid, AXObserverCreate(pid, callback, &token) == .success,
                  let token else { stop(); return }
            for name in [kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
                         kAXUIElementDestroyedNotification] {
                AXObserverAddNotification(token, window.axElement, name as CFString,
                                          Unmanaged.passUnretained(self).toOpaque())
            }
            observers.append(token)
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(token), .commonModes)
        }
    }

    static func intact(_ frames: [CGRect]) -> Bool {
        guard frames.count == 2 || frames.count == 3, frames.allSatisfy(\.isValidWindowFrame) else { return false }
        for i in frames.indices {
            for j in frames.indices where i < j {
                let a = frames[i], b = frames[j]
                let gapX = max(a.minX - b.maxX, b.minX - a.maxX)
                let gapY = max(a.minY - b.maxY, b.minY - a.maxY)
                guard abs(max(gapX, gapY) - GlassJoin.gap) <= 2, min(gapX, gapY) < -32 else { return false }
            }
        }
        return true
    }

    private var joining: Bool {
        UserDefaults.standard.object(forKey: GlassJoin.preference) as? Bool != false &&
            !ApplicationToggle.shortcutsDisabled
    }

    private var enabled: Bool {
        joining && UserDefaults.standard.bool(forKey: Self.preference) && !NSEvent.modifierFlags.contains(.option)
    }

    private func allowed(_ window: AccessibilityElement) -> Bool {
        guard let id = window.bundleIdentifier,
              Defaults.disabledApps.typedValue?.contains(id) != true,
              AppControlAccess.mayControl(bundleIdentifier: id) else { return false }
        return window.isFullScreen != true && window.axElement.isValueSettable(.minimized) == true
    }

    // AXWindowMiniaturized arrives at the *end* of the Dock animation. Arm
    // only on the actual enabled yellow button of this group's target.
    func press(windowID: CGWindowID?, at point: CGPoint?, bypass: Bool) {
        generation += 1
        press = nil
        reflow.invalidate()
        if !folded, let windowID, ids.contains(windowID) { refreshLayout() }
        guard !bypass, !folded, let point, !ids.isEmpty, ids.count == elements.count,
              let windowID = windowID ?? AccessibilityElement.windowInfoUnderCursor(
                at: point, windows: WindowUtil.getWindowList(forceRefresh: true))?.id,
              let source = ids.firstIndex(of: windowID), enabled,
              let frame = WindowUtil.getWindowFrame(id: windowID),
              point.y >= frame.minY, point.y < frame.minY + 80,
              let button = elements[source].minimizeButtonFrame, button.contains(point),
              elements.allSatisfy({ allowed($0) && $0.isMinimized == false }) else { return }
        let frames = elements.map(\.frame)
        guard Self.intact(frames) else { return }
        press = Press(source: source, button: button, frames: frames)
    }

    func release(at point: CGPoint?, bypass: Bool) {
        defer { press = nil }
        guard !bypass, let press, let point, press.button.contains(point), enabled else { return }
        confirmDockMotion(press, ticket: generation, retries: 15)
    }

    // Genie may stretch toward the Dock before shrinking. Ignore title bar
    // movement and single-point rounding in the absence of a size change.
    static func dockMotion(from initial: CGRect, to current: CGRect) -> Bool {
        abs(initial.width - current.width) > 1 || abs(initial.height - current.height) > 1
    }

    // A cancelled click must not fold the others. WindowServer exposes the
    // first animated bounds while querying the source over AX can block.
    private func confirmDockMotion(_ press: Press, ticket: Int, retries: Int) {
        guard ticket == generation, !folded, enabled,
              let current = WindowUtil.getWindowFrame(id: ids[press.source]) else { return }
        let initial = press.frames[press.source]
        if Self.dockMotion(from: initial, to: current) {
            let others = elements.indices.filter { $0 != press.source }
            guard others.allSatisfy({ i in
                allowed(elements[i]) && elements[i].isMinimized == false &&
                    press.frames[i].isNear(elements[i].frame)
            }) else { return }
            folded = true
            for i in others { elements[i].axElement.setValue(.minimized, true) }
        } else if retries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.008) { [weak self] in
                self?.confirmDockMotion(press, ticket: ticket, retries: retries - 1)
            }
        }
    }

    private func changed(_ source: AXUIElement, name: String) {
        guard UserDefaults.standard.bool(forKey: Self.preference) else { return }
        let minimize = name == kAXWindowMiniaturizedNotification
        guard minimize != folded, elements.contains(where: { CFEqual($0.axElement, source) }) else { return }
        guard enabled, Self.intact(elements.map(\.frame)), elements.allSatisfy(allowed) else { stop(); return }
        folded = minimize
        for window in elements where !CFEqual(window.axElement, source) && window.isMinimized == !minimize {
            window.axElement.setValue(.minimized, minimize)
        }
    }
}

extension GlassGroup {
    /// Identify a complete rectangular tiling before redistributing space.
    /// Preserve the window order and the remaining divider's position.
    static func filling(_ frames: [CGRect], removing index: Int) -> [CGRect]? {
        guard frames.indices.contains(index), intact(frames) else { return nil }
        let bounds = frames.reduce(CGRect.null) { $0.union($1) }
        for stacked in [false, true] {
            let tiles = frames.map { GlassJoin.axis($0, stacked) }
            let box = GlassJoin.axis(bounds, stacked)
            guard let long = tiles.firstIndex(where: {
                abs($0.minY - box.minY) <= 3 && abs($0.maxY - box.maxY) <= 3
            }) else { continue }
            let rest = tiles.indices.filter { $0 != long }
            let column = rest.map { tiles[$0] }.reduce(CGRect.null) { $0.union($1) }
            guard abs(column.minY - box.minY) <= 3, abs(column.maxY - box.maxY) <= 3,
                  rest.allSatisfy({ abs(tiles[$0].minX - column.minX) <= 3 &&
                                    abs(tiles[$0].maxX - column.maxX) <= 3 }) else { continue }
            if frames.count == 2 { return [bounds] }
            return tiles.indices.filter { $0 != index }.map { i in
                var result = tiles[i]
                if index == long {
                    result.origin.x = box.minX
                    result.size.width = box.width
                } else if i != long {
                    result = column
                }
                return GlassJoin.axis(result, stacked)
            }
        }
        return nil
    }

    func refreshLayout() {
        guard !folded, !ids.isEmpty else { return }
        let frames = ids.compactMap(WindowUtil.getWindowFrame)
        if frames.count == ids.count && Self.intact(frames) { layout = frames }
    }

    func detached(_ id: CGWindowID?, initial: CGRect?) {
        guard let id, let i = ids.firstIndex(of: id), let initial,
              layout[i].isNear(initial), let frame = WindowUtil.getWindowFrame(id: id),
              hypot(initial.minX - frame.minX, initial.minY - frame.minY) > 18 else { return }
        remove(at: i)
    }

    private func remove(at i: Int) {
        guard !folded, joining, ids.indices.contains(i),
              let targets = Self.filling(layout, removing: i) else { return }
        let keep = ids.indices.filter { $0 != i }
        let survivors = keep.map { elements[$0] }
        let before = keep.map { layout[$0] }
        let numbers = keep.map { ids[$0] }
        stop()
        let ticket = reflow.current
        // A minimized or hidden neighbor is not a vacancy. Never rearrange
        // windows on a different Space, or after an unrelated move.
        let visible = WindowUtil.getWindowList(forceRefresh: true)
        guard numbers.indices.allSatisfy({ j in
            visible.contains { $0.id == numbers[j] && $0.frame.isNear(before[j]) }
        }), NSScreen.screens.contains(where: { screen in
            targets.allSatisfy { screen.frame.screenFlipped.insetBy(dx: -2, dy: -2).contains($0) }
        }) else { return }
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        worker.async { [weak self] in
            guard let self, self.reflow.current == ticket,
                  survivors.indices.allSatisfy({ j in
                      let w = survivors[j]
                      guard let bundle = w.bundleIdentifier, AppControlAccess.mayControl(bundleIdentifier: bundle),
                            Defaults.disabledApps.typedValue?.contains(bundle) != true else { return false }
                      return w.windowId == numbers[j] && w.frame.isNear(before[j]) && w.isMinimized == false &&
                          w.isFullScreen != true && w.isResizable()
                  }) else { return }
            let start = CACurrentMediaTime()
            var last = before
            while self.reflow.current == ticket {
                let t = animate ? min(1, (CACurrentMediaTime() - start) / 0.22) : 1
                let p = 1 - pow(1 - t, 3)
                for j in survivors.indices where targets[j] != before[j] {
                    let next = GlassJoin.interpolate(before[j], targets[j], p)
                    guard self.reflow.current == ticket else { return }
                    if next != last[j] {
                        survivors[j].setImmediateFrame(next, from: last[j], sizeFirst: false)
                        last[j] = next
                    }
                }
                if t >= 1 { break }
                Thread.sleep(forTimeInterval: 0.009)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.reflow.current == ticket else { return }
                for id in numbers {
                    AppDelegate.windowHistory.lastRectangleActions.removeValue(forKey: id)
                }
                if survivors.count == 2 { self.follow(survivors) }
            }
        }
    }
}

extension GlassGroup {
    /// A relaunch loses AX observers. Only resume a full-display, exposed
    /// glass T, never an arbitrary pair of independently placed windows.
    func resumeTiles() {
        guard joining, ids.isEmpty else { return }
        let windows = WindowUtil.getWindowList(forceRefresh: true).filter {
            $0.level == 0 && $0.alpha > 0 && $0.isOnScreen
        }
        for screen in NSScreen.screens {
            let area = screen.visibleFrame.screenFlipped
            for candidate in windows where area.contains(candidate.frame.centerPoint) {
                let r = candidate.frame
                let points = [CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.midY),
                              CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.midX, y: r.maxY)]
                for point in points {
                    guard let pair = SharedDivider.find(at: point, windows: windows, screen: area,
                                                        eventWindow: candidate.id), pair.members.count == 3 else { continue }
                    let infos = pair.members.map(\.info)
                    let frames = infos.map(\.frame)
                    guard frames.reduce(CGRect.null, { $0.union($1) }).isNear(area, tolerance: 3),
                          Self.filling(frames, removing: 0) != nil, SharedDividerDrag.allowed(pair),
                          infos.allSatisfy({ w in windows.first { $0.frame.contains(w.frame.centerPoint) }?.id == w.id })
                    else { continue }
                    let members = infos.compactMap { SharedDividerDrag.resolve($0, near: $0.frame) }
                    guard members.count == 3 else { continue }
                    follow(members)
                    return
                }
            }
        }
    }
}
