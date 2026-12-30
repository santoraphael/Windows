import AppKit

// The main thread supplies snapshots. The tap synchronizes the crossing
// event and the hardware cursor without a round trip through the main queue.
final class PassageMotion {
    private let lock = NSLock()
    private var allowed = false
    private var routes = [EdgePassage]()
    private var displays = [PhysicalDisplay]()
    private var desk: ThreeDisplayDesk?
    private var tracking = DisplayContinuity()
    private var pressure = PassagePressure()
    private var missionControl = false
    private var probing = false
    private var nextProbe: TimeInterval = 0
    private let checkMissionControl: () -> Bool
    private let moveCursor: (CGPoint) -> CGError

    init(moveCursor: @escaping (CGPoint) -> CGError = { _ in .success },
         checkMissionControl: @escaping () -> Bool = { MissionControl.isActive }) {
        self.moveCursor = moveCursor
        self.checkMissionControl = checkMissionControl
    }

    func setAllowed(_ value: Bool) {
        lock.withLock {
            allowed = value
            reset()
        }
    }

    func configure(routes: [EdgePassage], displays: [PhysicalDisplay]) {
        lock.withLock {
            self.routes = routes
            self.displays = displays
            desk = ThreeDisplayDesk(displays)
            reset()
        }
    }

    private func reset() {
        tracking.reset()
        pressure = PassagePressure()
    }

    // AX can stall for multiple frames. Sample while the mouse is moving,
    // with at most one query outstanding and no AX work under the lock.
    private func refreshMissionControl(_ time: TimeInterval) {
        guard !probing, time >= nextProbe else { return }
        nextProbe = time + 0.2
        probing = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let active = self.checkMissionControl()
            self.lock.withLock {
                self.probing = false
                self.missionControl = active
                if active { self.reset() }
            }
        }
    }

    func transform(_ type: CGEventType, _ event: CGEvent) {
        guard let point = destination(type, event) else { return }
        // Editing the event alone leaves the next hardware sample relative
        // to the native landing. Warp outside the lock, without posting an
        // event or changing the physical movement deltas.
        guard moveCursor(point) == .success else {
            lock.withLock { reset() }
            return
        }
        event.location = point
    }

    func destination(_ type: CGEventType, _ event: CGEvent) -> CGPoint? {
        lock.lock()
        defer { lock.unlock() }
        let dragging = type == .leftMouseDragged
        guard allowed, dragging || type == .mouseMoved, !event.flags.contains(.maskAlternate),
              !ApplicationToggle.shortcutsDisabled else { reset(); return nil }
        let time = Double(event.timestamp) / 1_000_000_000
        refreshMissionControl(time)
        guard !missionControl else { return nil }
        let delta = CGPoint(x: CGFloat(event.getIntegerValueField(.mouseEventDeltaX)),
                            y: CGFloat(event.getIntegerValueField(.mouseEventDeltaY)))
        let point = event.location
        if !displays.isEmpty,
           let target = tracking.crossing(point, delta: delta, time: time,
                                          dragging: dragging, displays: displays, routes: routes, desk: desk) {
            pressure.reset()
            return target
        }
        guard let route = pressure.push(point, delta: delta, time: time, dragging: dragging,
                                        routes: routes, continuous: !displays.isEmpty) else { return nil }
        let target = route.landing(from: point, dragging: dragging)
        tracking.arrived(at: target, time: time, dragging: dragging)
        return target
    }
}
