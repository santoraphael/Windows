import AppKit

/// Native resizing owns the grabbed edge. Only move its visible neighbor,
/// preserving the pair's outer bounds and the original seam, including rounding.
struct SharedDivider {
    static let preference = "windows.sharedDivider"
    let first: WindowInfo
    let second: WindowInfo
    let stacked: Bool

    // Work left-to-right in AX coordinates, transposing top/bottom pairs.
    private static func transpose(_ r: CGRect, _ stacked: Bool) -> CGRect {
        stacked ? CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width) : r
    }
    private func axis(_ r: CGRect) -> CGRect { Self.transpose(r, stacked) }

    static func find(at point: CGPoint, windows: [WindowInfo], screen: CGRect,
                     eventWindow: CGWindowID?) -> Self? {
        guard screen.contains(point) else { return nil }
        let visible = windows.filter { $0.isOnScreen && $0.alpha > 0 && $0.level == 0 && !$0.frame.isEmpty }
        for stacked in [false, true] {
            let dx: CGFloat = stacked ? 0 : 12
            let dy: CGFloat = stacked ? 12 : 0
            guard let a = visible.first(where: { $0.frame.contains(CGPoint(x: point.x - dx, y: point.y - dy)) }),
                  let b = visible.first(where: { $0.frame.contains(CGPoint(x: point.x + dx, y: point.y + dy)) }),
                  a.id != b.id, eventWindow == nil || eventWindow == a.id || eventWindow == b.id,
                  screen.insetBy(dx: -2, dy: -2).contains(a.frame.union(b.frame))
            else { continue }
            let l = transpose(a.frame, stacked), r = transpose(b.frame, stacked)
            let p = stacked ? CGPoint(x: point.y, y: point.x) : point
            guard abs(l.maxX - r.minX) <= 2, abs(l.maxX - p.x) <= 8, abs(r.minX - p.x) <= 8,
                  abs(l.minY - r.minY) <= 3, abs(l.maxY - r.maxY) <= 3,
                  p.y >= l.minY + 12, p.y <= l.maxY - 12 else { continue }
            return SharedDivider(first: a, second: b, stacked: stacked)
        }
        return nil
    }

    func driver(_ a: CGRect, _ b: CGRect) -> Bool? {
        let changedA = !first.frame.isNear(a, tolerance: 0.5)
        let changedB = !second.frame.isNear(b, tolerance: 0.5)
        guard changedA != changedB else { return nil }
        return changedA
    }

    func isAnchored(_ rect: CGRect, firstSide: Bool) -> Bool {
        guard rect.isValidWindowFrame else { return false }
        let old = axis(firstSide ? first.frame : second.frame), current = axis(rect)
        return abs(current.minY - old.minY) <= 1 && abs(current.maxY - old.maxY) <= 1
            && abs(firstSide ? current.minX - old.minX : current.maxX - old.maxX) <= 1
    }

    func neighbor(of driver: CGRect, firstSide: Bool, minimum: CGSize) -> CGRect? {
        guard isAnchored(driver, firstSide: firstSide) else { return nil }
        let l = axis(first.frame), r = axis(second.frame)
        let gap = r.minX - l.maxX
        let minWidth = max(1, stacked ? minimum.height : minimum.width)
        var other = firstSide ? r : l
        let available = firstSide ? r.maxX - axis(driver).maxX - gap : axis(driver).minX - l.minX - gap
        other.size.width = max(available, min(minWidth, other.width))
        if firstSide { other.origin.x = r.maxX - other.width }
        return axis(other)
    }

    func anchored(_ accepted: CGRect, firstSide: Bool) -> CGRect {
        var frame = axis(accepted)
        frame.origin.x = firstSide ? axis(first.frame).minX : axis(second.frame).maxX - frame.width
        return axis(frame)
    }
}

/// One session per mouse-down. All AX work runs serially, without intercepting
/// mouse events, focusing the neighbor, or enqueuing a write for every pixel.
final class SharedDividerDrag {
    private static let queue = DispatchQueue(label: "local.janelinhas.divider", qos: .userInteractive)
    private let pair: SharedDivider
    private let readFrame: (CGWindowID) -> CGRect?
    private let lookup: (WindowInfo, CGRect) -> AccessibilityElement?
    private let epoch = OperationEpoch()
    private var active: Bool { epoch.current == 0 }
    private var inFlight = false
    private var pending = false
    private var released = false
    private var settled: DispatchWorkItem?
    // Worker-only state.
    private var drivesFirst: Bool?
    private var follower: AccessibilityElement?
    private var minimum = CGSize.zero
    private var lastAccepted: CGRect?

    init(pair: SharedDivider, readFrame: @escaping (CGWindowID) -> CGRect?,
         lookup: @escaping (WindowInfo, CGRect) -> AccessibilityElement?) {
        self.pair = pair
        self.readFrame = readFrame
        self.lookup = lookup
    }

    convenience init?(_ point: CGPoint?, eventWindow: CGWindowID?) {
        guard UserDefaults.standard.object(forKey: SharedDivider.preference) as? Bool != false,
              !ApplicationToggle.shortcutsDisabled, let point,
              let screen = NSScreen.screens.map({ $0.frame.screenFlipped }).first(where: { $0.contains(point) })
        else { return nil }
        if let eventWindow, let frame = WindowUtil.getWindowFrame(id: eventWindow),
           frame.insetBy(dx: 9, dy: 9).contains(point) { return nil }
        guard let pair = SharedDivider.find(at: point, windows: WindowUtil.getWindowList(forceRefresh: true),
                                            screen: screen, eventWindow: eventWindow) else { return nil }
        for info in [pair.first, pair.second] {
            guard info.pid != getpid(), let app = NSRunningApplication(processIdentifier: info.pid),
                  app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  Defaults.disabledApps.typedValue?.contains(id) != true,
                  AppControlAccess.mayControl(bundleIdentifier: id) else { return nil }
        }
        self.init(pair: pair, readFrame: WindowUtil.getWindowFrame, lookup: Self.resolve)
    }

    func cancel() {
        epoch.invalidate()
        settled?.cancel()
    }

    func drag() {
        guard active, !released else { return }
        if inFlight { pending = true; return }
        pending = false
        inFlight = true
        Self.queue.async { [weak self] in
            self?.update(final: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { [weak self] in
                guard let self else { return }
                self.inFlight = false
                if self.pending {
                    self.drag()
                } else if self.active && !self.released {
                    // A drag event can arrive before the native AppKit resize.
                    // Take one trailing sample when the pointer stops moving.
                    Self.queue.async { [weak self] in self?.update(final: false) }
                }
            }
        }
    }

    func finish() {
        guard !released, active else { return }
        released = true
        // The last WindowServer frame can trail the button-up event.
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.active else { return }
            self.update(final: true)
        }
        settled = task
        Self.queue.asyncAfter(deadline: .now() + 0.055, execute: task)
    }

    private static func resolve(_ info: WindowInfo, near frame: CGRect) -> AccessibilityElement? {
        let owner = AccessibilityElement(info.pid)
        owner.setMessagingTimeout(0.12)
        guard let elements = owner.windowElements else { return nil }
        var matches = [AccessibilityElement]()
        for e in elements {
            e.setMessagingTimeout(0.12)
            if let id = e.windowId {
                if id == info.id { matches = [e]; break }
            } else if frame.isNear(e.frame) { matches.append(e) }
        }
        guard matches.count == 1, let e = matches.first, e.isStandardWindow == true,
              e.isFullScreen != true, e.isMinimized != true, e.axElement.getValue(.modal) as? Bool != true,
              e.axElement.isValueSettable(.size) == true, e.axElement.isValueSettable(.position) == true,
              frame.isNear(e.frame) else { return nil }
        return e
    }

    func update(final: Bool) {
        guard active, let a = readFrame(pair.first.id),
              let b = readFrame(pair.second.id),
              let left = drivesFirst ?? pair.driver(a, b) else { return }
        let source = left ? a : b, current = left ? b : a
        let other = left ? pair.second : pair.first
        guard pair.isAnchored(source, firstSide: left),
              (lastAccepted ?? other.frame).isNear(current),
              pair.isAnchored(current, firstSide: !left) else { return }
        if follower == nil {
            guard let window = lookup(other, current) else { return }
            drivesFirst = left
            follower = window
            lastAccepted = current
            minimum = window.minimumSize ?? .zero
        }
        guard let window = follower, active,
              let target = pair.neighbor(of: source, firstSide: left, minimum: minimum) else { return }
        if !current.isNear(target, tolerance: 0.5) {
            guard current.isNear(window.frame), active else { return }
            window.setImmediateFrame(target, from: current, sizeFirst: target.width < current.width || target.height < current.height)
            guard active else { return }
            let actual = window.frame
            guard actual.isValidWindowFrame else { return }
            let anchored = pair.anchored(actual, firstSide: !left)
            if active, !actual.isNear(anchored, tolerance: 0.5) {
                window.setImmediateFrame(anchored, from: actual, sizeFirst: false)
            }
            lastAccepted = anchored
            // Some apps only expose their minimum by refusing a smaller size.
            if anchored.width > target.width { minimum.width = anchored.width }
            if anchored.height > target.height { minimum.height = anchored.height }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.active else { return }
                AppDelegate.windowHistory.lastRectangleActions.removeValue(forKey: other.id)
            }
        }
        // Never fight the native drag. Reconcile an app's minimum on release.
        guard final, active, let accepted = lastAccepted, accepted.isNear(window.frame),
              let limit = pair.neighbor(of: accepted, firstSide: !left, minimum: .zero),
              !source.isNear(limit, tolerance: 1),
              let driver = lookup(left ? pair.first : pair.second, source), active else { return }
        driver.setImmediateFrame(limit, from: source, sizeFirst: true)
    }
}
