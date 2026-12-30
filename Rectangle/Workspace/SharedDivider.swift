import AppKit

/// Native resizing owns the grabbed edge. The same divider may run along
/// two stacked windows on one side. Move each exposed edge by the same
/// amount so the outside bounds and any gaps survive the gesture.
struct SharedDivider {
    static let preference = "windows.sharedDivider"
    let first: WindowInfo
    let second: WindowInfo
    let stacked: Bool

    struct Member {
        let info: WindowInfo
        let firstSide: Bool
    }
    private(set) var companion: Member?
    var members: [Member] {
        var result = [Member(info: first, firstSide: true), Member(info: second, firstSide: false)]
        if let companion { result.append(companion) }
        return result
    }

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
            let p = stacked ? CGPoint(x: point.y, y: point.x) : point
            func hit(_ x: CGFloat, _ y: CGFloat) -> WindowInfo? {
                let probe = stacked ? CGPoint(x: y, y: x) : CGPoint(x: x, y: y)
                return visible.first { $0.frame.contains(probe) }
            }

            // At the center of a T the opposite probe may land in the gutter.
            // Also sample just off center if we know which edge was grabbed.
            for offset: CGFloat in eventWindow == nil ? [0] : [0, -20, 20] {
                // Probe beyond the grab radius (8 pt) plus the maximum gutter (12 pt).
                guard let a = hit(p.x - 21, p.y + offset), let b = hit(p.x + 21, p.y + offset),
                      a.id != b.id, eventWindow == nil || eventWindow == a.id || eventWindow == b.id,
                      screen.insetBy(dx: -2, dy: -2).contains(a.frame.union(b.frame)) else { continue }
                var pair = SharedDivider(first: a, second: b, stacked: stacked)
                let l = pair.axis(a.frame), r = pair.axis(b.frame)
                guard (-2...14).contains(r.minX - l.maxX),
                      min(abs(l.maxX - p.x), abs(r.minX - p.x)) <= 8 else { continue }

                let sameStart = abs(l.minY - r.minY) <= 3
                let sameEnd = abs(l.maxY - r.maxY) <= 3
                if sameStart && sameEnd {
                    guard offset == 0, p.y >= max(l.minY, r.minY) + 12,
                          p.y <= min(l.maxY, r.maxY) - 12 else { continue }
                    return pair
                }
                guard sameStart || sameEnd else { continue }

                // Require a visible third window that completes the shorter side.
                // Don't link a merely overlapping neighbor or a corner drag.
                let onLeft = l.height < r.height
                let (short, long) = onLeft ? (l, r) : (r, l)
                let grabbedLong = eventWindow == (onLeft ? b.id : a.id)
                guard p.y >= long.minY + 12, p.y <= long.maxY - 12,
                      grabbedLong || (offset == 0 && p.y >= short.minY + 12 && p.y <= short.maxY - 12)
                else { continue }
                let x = onLeft ? short.maxX - 12 : short.minX + 12
                let y = sameStart ? (short.maxY + long.maxY) / 2 : (long.minY + short.minY) / 2
                guard let third = hit(x, y), third.id != a.id, third.id != b.id,
                      screen.insetBy(dx: -2, dy: -2).contains(third.frame) else { continue }
                let t = pair.axis(third.frame)
                guard abs(t.minX - short.minX) <= 3, abs(t.maxX - short.maxX) <= 3,
                      abs(sameStart ? t.maxY - long.maxY : t.minY - long.minY) <= 3,
                      (-2...14).contains(sameStart ? t.minY - short.maxY : short.minY - t.maxY)
                else { continue }
                pair.companion = Member(info: third, firstSide: onLeft)
                return pair
            }
        }
        return nil
    }

    /// Use the full gutter, or a narrow resize strip for flush tiles.
    var gutter: CGRect? {
        let a = axis(first.frame), b = axis(second.frame)
        let gap = max(8, b.minX - a.maxX)
        let start = (a.maxX + b.minX - gap) / 2
        let span = a.union(b)
        guard span.height > 24 else { return nil }
        return axis(CGRect(x: start, y: span.minY + 12, width: gap, height: span.height - 24))
    }

    static func handle(at point: CGPoint, windows: [WindowInfo], screen: CGRect) -> Self? {
        let visible = windows.filter { $0.isOnScreen && $0.alpha > 0 && $0.level == 0 && !$0.frame.isEmpty }
        guard visible.contains(where: {
            $0.frame.insetBy(dx: -15, dy: -15).contains(point) && !$0.frame.insetBy(dx: 5, dy: 5).contains(point)
        }) else { return nil }
        // At a T intersection only the long side may be under a probe.
        for offset in [CGPoint(x: -21, y: 0), CGPoint(x: 21, y: 0),
                       CGPoint(x: 0, y: -21), CGPoint(x: 0, y: 21)] {
            let probe = CGPoint(x: point.x + offset.x, y: point.y + offset.y)
            guard let edge = visible.first(where: { $0.frame.contains(probe) }),
                  let pair = find(at: point, windows: visible, screen: screen, eventWindow: edge.id),
                  pair.gutter?.contains(point) == true else { continue }
            // Never place the grip over a foreground window spanning the seam.
            let ids = pair.members.map { $0.info.id }
            if let covering = visible.firstIndex(where: { $0.frame.contains(point) }),
               !ids.contains(visible[covering].id),
               visible[covering...].contains(where: { ids.contains($0.id) }) { return nil }
            return pair
        }
        return nil
    }

    func driver(_ a: CGRect, _ b: CGRect) -> Bool? {
        let changedA = !first.frame.isNear(a, tolerance: 0.5)
        let changedB = !second.frame.isNear(b, tolerance: 0.5)
        guard changedA != changedB else { return nil }
        return changedA
    }

    func displacement(_ rect: CGRect, of member: Member) -> CGFloat? {
        guard rect.isValidWindowFrame else { return nil }
        let old = axis(member.info.frame), current = axis(rect)
        guard abs(current.minY - old.minY) <= 1, abs(current.maxY - old.maxY) <= 1,
              abs(member.firstSide ? current.minX - old.minX : current.maxX - old.maxX) <= 1
        else { return nil }
        return (current.width - old.width) * (member.firstSide ? 1 : -1)
    }

    func limited(_ delta: CGFloat, by member: Member, minimum: CGSize) -> CGFloat {
        let width = axis(member.info.frame).width
        let room = max(0, width - max(1, stacked ? minimum.height : minimum.width))
        return member.firstSide ? max(-room, delta) : min(room, delta)
    }

    func frame(_ member: Member, shiftedBy delta: CGFloat) -> CGRect {
        var frame = axis(member.info.frame)
        if member.firstSide {
            frame.size.width += delta
        } else {
            frame.origin.x += delta
            frame.size.width -= delta
        }
        return axis(frame)
    }

    func anchored(_ accepted: CGRect, member: Member) -> CGRect {
        var frame = axis(accepted)
        let old = axis(member.info.frame)
        frame.origin.x = member.firstSide ? old.minX : old.maxX - frame.width
        return axis(frame)
    }

    func neighbor(of driver: CGRect, firstSide: Bool, minimum: CGSize) -> CGRect? {
        let source = members[firstSide ? 0 : 1], other = members[firstSide ? 1 : 0]
        guard let delta = displacement(driver, of: source) else { return nil }
        return frame(other, shiftedBy: limited(delta, by: other, minimum: minimum))
    }
}

/// One session per mouse-down. Samples are serialized and coalesced. Within
/// one sample, independent applications can resize at the same time.
final class SharedDividerDrag {
    private static let queue = DispatchQueue(label: "local.janelinhas.divider", qos: .userInteractive)
    private let pair: SharedDivider
    private let readFrame: (CGWindowID) -> CGRect?
    private let lookup: (WindowInfo, CGRect) -> AccessibilityElement?
    private let snapshot: (([CGWindowID]) -> [WindowInfo])?
    private let epoch = OperationEpoch()
    private var active: Bool { epoch.current == 0 }
    private var inFlight = false
    private var pending = false
    private var latestShift: CGFloat?
    private var released = false
    private var settled: DispatchWorkItem?
    // Worker-only state.
    private var drivesFirst: Bool?
    // Each worker owns exactly one follower until concurrentPerform returns.
    private final class Follower {
        let member: SharedDivider.Member
        let window: AccessibilityElement
        let minimum: CGSize
        var accepted: CGRect
        var increment: CGFloat?
        var roundedLastRequest = false
        var achieved: CGFloat?
        var fastResize = false

        init(member: SharedDivider.Member, window: AccessibilityElement, minimum: CGSize, accepted: CGRect) {
            self.member = member
            self.window = window
            self.minimum = minimum
            self.accepted = accepted
        }
    }
    private var independentApps = false
    private var followers = [Follower]() {
        didSet {
            // Windows of the same app share its AX state. Keep those writes
            // ordered, and never send in-process AppKit calls to workers.
            let pids = Set(followers.compactMap { $0.window.pid })
            independentApps = pids.count == followers.count && pids.count > 1 && !pids.contains(getpid())
        }
    }

    // Main queue only. Geometry is in global AX coordinates, in member order.
    // An empty array ends a previously shown preview.
    var onFrames: (([CGRect]) -> Void)?
    var onSettled: (() -> Void)?
    private var showingPreview = false

    private func endPreview() {
        if showingPreview {
            showingPreview = false
            onFrames?([])
        }
    }

    init(pair: SharedDivider, readFrame: @escaping (CGWindowID) -> CGRect?,
         lookup: @escaping (WindowInfo, CGRect) -> AccessibilityElement?,
         snapshot: (([CGWindowID]) -> [WindowInfo])? = nil) {
        self.snapshot = snapshot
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
        guard Self.allowed(pair) else { return nil }
        self.init(pair: pair, readFrame: WindowUtil.getWindowFrame, lookup: Self.resolve)
    }

    static func allowed(_ pair: SharedDivider) -> Bool {
        for member in pair.members {
            let info = member.info
            guard info.pid != getpid(), let app = NSRunningApplication(processIdentifier: info.pid),
                  app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  Defaults.disabledApps.typedValue?.contains(id) != true,
                  AppControlAccess.mayControl(bundleIdentifier: id) else { return false }
        }
        return true
    }

    func cancel() {
        epoch.invalidate()
        settled?.cancel()
        endPreview()
    }

    func beginHandle() {
        showingPreview = true
        onFrames?(pair.members.map { $0.info.frame })
    }

    func drag(shift: CGFloat? = nil) {
        guard active, !released else { return }
        latestShift = shift
        if inFlight { pending = true; return }
        pending = false
        inFlight = true
        // Budget from submission, not completion. Slow AX clients already
        // consumed the frame interval, so process the latest point immediately.
        let deadline = DispatchTime.now() + 1.0 / 120
        Self.queue.async { [weak self] in
            self?.update(final: false, shift: shift)
            DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in
                guard let self else { return }
                self.inFlight = false
                if self.pending {
                    self.drag(shift: self.latestShift)
                } else if shift == nil && self.active && !self.released {
                    // A drag event can arrive before the native AppKit resize.
                    // Take one trailing sample when the pointer stops moving.
                    Self.queue.async { [weak self] in self?.update(final: false, shift: shift) }
                }
            }
        }
    }

    func finish(shift: CGFloat? = nil) {
        guard !released, active else { return }
        released = true
        // The last WindowServer frame can trail the button-up event.
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.active else { return }
            self.update(final: true, shift: shift)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.active else { return }
                self.endPreview()
                self.onSettled?()
            }
        }
        settled = task
        Self.queue.asyncAfter(deadline: .now() + (shift == nil ? 0.055 : 0), execute: task)
    }

    static func resolve(_ info: WindowInfo, near frame: CGRect) -> AccessibilityElement? {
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

    func update(final: Bool, shift: CGFloat? = nil) {
        if let shift {
            moveHandle(by: shift.rounded(), final: final)
            return
        }
        guard active, let a = readFrame(pair.first.id), let b = readFrame(pair.second.id),
              let left = drivesFirst ?? pair.driver(a, b) else { return }
        let members = pair.members
        let driver = members[left ? 0 : 1], source = left ? a : b
        guard let delta = pair.displacement(source, of: driver) else { return }

        // Resolve and validate the whole set before the first write. If one
        // app is unavailable or a third window has moved, leave the rest alone.
        if drivesFirst == nil {
            var resolved = [Follower]()
            for member in members where member.info.id != driver.info.id {
                let info = member.info
                guard active, let window = lookup(info, info.frame) else { return }
                resolved.append(Follower(member: member, window: window,
                                         minimum: window.minimumSize ?? .zero, accepted: info.frame))
            }
            followers = resolved
            drivesFirst = left
        }
        for (i, follower) in followers.enumerated() {
            let observed = i == 0 ? (left ? b : a) : readFrame(follower.member.info.id)
            guard active, let current = observed,
                  follower.accepted.isNear(current),
                  pair.displacement(current, of: follower.member) != nil else { return }
        }

        guard resizeFollowers(by: delta, final: final) else { return }

        if !final {
            var frames = followers.map(\.accepted)
            frames.insert(source, at: left ? 0 : 1)
            publish(frames)
            return
        }

        // Never fight the native drag. Reconcile minimums and size increments
        // against the actual frame accepted on the opposite side on release.
        guard active, let opposite = followers.first,
              let limit = pair.neighbor(of: opposite.accepted, firstSide: !left, minimum: .zero),
              !source.isNear(limit, tolerance: 1),
              followers.allSatisfy({ $0.accepted.isNear($0.window.frame) }),
              let window = lookup(driver.info, source), active else { return }
        window.setImmediateFrame(limit, from: source, sizeFirst: true)
    }

    /// A drag in the gap has no native driver. Resolve *every* member before
    /// moving any of them, then compute all rectangles from the mouse-down
    /// geometry. A minimum revealed by an app constrains the entire divider.
    private func moveHandle(by delta: CGFloat, final: Bool) {
        guard active else { return }
        if followers.isEmpty {
            var resolved = [Follower]()
            for m in pair.members {
                guard active, let w = lookup(m.info, m.info.frame) else { return }
                resolved.append(Follower(member: m, window: w, minimum: w.minimumSize ?? .zero,
                                         accepted: m.info.frame))
            }
            followers = resolved
            if independentApps && followers.count == 3 && !pair.stacked {
                for follower in followers {
                    let app = AccessibilityElement(follower.member.info.pid)
                    app.setMessagingTimeout(0.12)
                    follower.fastResize = app.axElement.getValue(.enhancedUserInterface) as? Bool != true
                }
            }
        }
        // Validate the complete group once per sample without blocking
        // on two accessibility reads per app before each resize.
        let observed = snapshot?(followers.map { $0.member.info.id })
        guard followers.allSatisfy({ follower in
            let id = follower.member.info.id
            let current: CGRect?
            if let observed {
                current = observed.first { $0.id == id && $0.isOnScreen }?.frame
            } else {
                current = readFrame(id)
            }
            guard let frame = current else { return false }
            return follower.accepted.isNear(frame) || (final && follower.accepted.isNear(follower.window.frame))
        }), resizeFollowers(by: delta, final: final) else { return }
        if !final { publish(followers.map(\.accepted)) }
    }

    /// Character grids round in both directions. A size accepted for this
    /// sample is not a permanent minimum. Keep the pointer-responsive side
    /// moving within the gutter and align the whole group on mouse-up.
    private func resizeFollowers(by delta: CGFloat, final: Bool) -> Bool {
        let previous = followers.map(\.accepted)
        func bounded(_ value: CGFloat) -> CGFloat {
            followers.reduce(value) { pair.limited($0, by: $1.member, minimum: $1.minimum) }
        }
        var shift = bounded(delta)
        var attempted = Set<CGFloat>()
        let gap = pair.stacked ? pair.second.frame.minY - pair.first.frame.maxY
                               : pair.second.frame.minX - pair.first.frame.maxX
        let slack = final ? 0 : min(8, max(0, gap - 2))
        // A hard limit or a grid step may change the shared displacement.
        // Retry only the affected peers, with a bounded number of proposals.
        proposals: while attempted.count <= followers.count && attempted.insert(shift).inserted {
            let shrinking = followers.indices.filter { i in
                let target = pair.frame(followers[i].member, shiftedBy: shift)
                let old = followers[i].accepted
                return target.width < old.width || target.height < old.height
            }
            let order = shrinking + followers.indices.filter { !shrinking.contains($0) }
            // Only parallelize the first live sample for this position.
            // Constraints, rollback and the final alignment remain serial.
            let parallel = independentApps && !final && attempted.count == 1
            if parallel {
                let requested = shift
                DispatchQueue.concurrentPerform(iterations: followers.count) { i in
                    self.followers[i].achieved = self.propose(requested, to: i, slack: slack)
                }
            }
            var revised: CGFloat?
            for i in order {
                let result = parallel ? followers[i].achieved : propose(shift, to: i, slack: slack)
                guard let achieved = result else { break proposals }
                if abs(achieved - shift) > slack {
                    // Keep within the available gap instead of jumping back
                    // to the preceding row when rounding is asymmetric.
                    let error = shift - achieved
                    let allowance = abs(error) <= 24 ? slack : 0
                    revised = bounded(achieved + (error < 0 ? -allowance : allowance))
                    break
                }
            }
            guard let revised else { return true }
            shift = revised
        }
        // Two incompatible clients must not leave a partially applied split.
        for i in followers.indices where active { _ = apply(previous[i], to: i) }
        return false
    }

    /// Learn increments for this gesture only. Once the first row or
    /// column changes, avoid repeated writes within the same cell.
    private func propose(_ shift: CGFloat, to i: Int, slack: CGFloat) -> CGFloat? {
        let member = followers[i].member
        func tryShift(_ value: CGFloat) -> CGFloat? {
            guard apply(pair.frame(member, shiftedBy: value), to: i, live: slack > 0) else { return nil }
            return pair.displacement(followers[i].accepted, of: member)
        }
        if let step = followers[i].increment {
            let snapped = (shift / step).rounded() * step
            let limited = pair.limited(snapped, by: member, minimum: followers[i].minimum)
            guard let accepted = tryShift(limited) else { return nil }
            if accepted == snapped { return accepted }
            followers[i].increment = nil
        }
        let previous = pair.displacement(followers[i].accepted, of: member)
        guard let accepted = tryShift(shift) else { return nil }
        let difference = abs(shift - accepted)
        let rounded = followers[i].roundedLastRequest
        followers[i].roundedLastRequest = difference > 0 && difference <= 24
        // A fast sample can jump multiple rows. Do not cache such a
        // jump if the nearest multiple could exceed the available slack.
        if let previous, rounded || difference > 0 {
            let step = abs(accepted - previous)
            if step >= 2, step <= 2 * slack + 1, difference < step,
               accepted.truncatingRemainder(dividingBy: step) == 0 {
                followers[i].increment = step
            }
        }
        return accepted
    }

    private func publish(_ frames: [CGRect]) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active, !self.released, let onFrames = self.onFrames else { return }
            self.showingPreview = true
            onFrames(frames)
        }
    }

    private func apply(_ target: CGRect, to index: Int, live: Bool = false) -> Bool {
        let follower = followers[index], window = follower.window
        guard active else { return false }
        if follower.accepted.isNear(target, tolerance: 0.5) { return true }
        func anchor(_ rect: CGRect) -> CGRect { pair.anchored(rect, member: follower.member) }
        let actual = live && follower.fastResize
            ? window.setLiveDividerFrame(target, from: follower.accepted, anchor: anchor)
            : window.setDividerFrame(target, from: follower.accepted, anchor: anchor)
        guard active, actual.isValidWindowFrame else { return false }
        followers[index].accepted = actual
        let id = follower.member.info.id
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active else { return }
            AppDelegate.windowHistory.lastRectangleActions.removeValue(forKey: id)
        }
        return true
    }
}
