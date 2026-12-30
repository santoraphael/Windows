import AppKit

/// Apply the new hardware origin and immediately resume relative motion.
/// As in SDL's Cocoa_WarpMouseGlobal, reassociate after the warp so local
/// input isn't held at the edge. Never disconnect or synthesize a click.
struct PassageCursor {
    var warp: (CGPoint) -> CGError = CGWarpMouseCursorPosition
    var resume: () -> CGError = { CGAssociateMouseAndMouseCursorPosition(1) }

    func move(to point: CGPoint) -> CGError {
        let result = warp(point)
        // Once the warp succeeds the event must agree with it, even if
        // the system refuses the request to resume immediately.
        if result == .success { _ = resume() }
        return result
    }
}

/// A menu-bar app cannot depend on foreground mouse association. For
/// ordinary moves, commit the new origin at HID level with local input
/// enabled. Never inject a click or a drag, or replay an old correction.
final class PassagePointer {
    private static let marker = Int64.random(in: 1 ... Int64.max)
    private let queue = DispatchQueue(label: "Windows.Pointer", qos: .userInteractive)
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var foreground = false
    private let post: (CGEvent) -> Void
    private let source: CGEventSource? = {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return nil }
        source.localEventsSuppressionInterval = 0
        source.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval)
        return source
    }()

    init(post: @escaping (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }) {
        self.post = post
    }

    func setForeground(_ value: Bool) {
        lock.withLock { foreground = value; generation &+= 1 }
    }

    func cancel() { lock.withLock { generation &+= 1 } }

    func transform(_ type: CGEventType, _ event: CGEvent, motion: PassageMotion) {
        guard event.getIntegerValueField(.eventSourceUserData) != Self.marker else { return }
        let (ticket, active) = lock.withLock { generation &+= 1; return (generation, foreground) }
        guard !active, type == .mouseMoved, let source else {
            motion.transform(type, event)
            return
        }
        guard let target = motion.destination(type, event) else { return }
        let flags = event.flags
        let deadline = DispatchTime.now() + .milliseconds(12)
        event.location = target
        queue.async { [weak self] in
            guard let self, let move = Self.sample(to: target, flags: flags, source: source),
                  !CGEventSource.buttonState(.combinedSessionState, button: .left),
                  !CGEventSource.buttonState(.combinedSessionState, button: .right),
                  !CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate),
                  DispatchTime.now() <= deadline,
                  self.lock.withLock({ self.generation == ticket }) else { return }
            self.post(move)
        }
    }

    private static func sample(to point: CGPoint, flags: CGEventFlags, source: CGEventSource) -> CGEvent? {
        guard let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                 mouseCursorPosition: point, mouseButton: .left) else { return nil }
        move.flags = flags
        move.setIntegerValueField(.eventSourceUserData, value: marker)
        move.setIntegerValueField(.mouseEventDeltaX, value: 0)
        move.setIntegerValueField(.mouseEventDeltaY, value: 0)
        return move
    }
}

final class PassageController: ObservableObject {
    static let preference = "windows.edgePassages"
    private static let settings = "windows.edgePassages.setups"
    private let defaults: UserDefaults
    private var monitor: EventMonitor?
    private let motion = PassageMotion(moveCursor: PassageCursor().move)
    private let pointer = PassagePointer()
    private var activityObservers: [NSObjectProtocol] = []
    private var started = false
    private var calibration: [String: [String: DisplayCalibration]]
    private var sizes = [String: CGSize]()
    private static let dimensions = "windows.physicalDisplayOffsets"
    private static let continuity = "windows.displayContinuity"
    @Published private(set) var displays: [PhysicalDisplay] = []
    @Published var continuous: Bool {
        didSet {
            defaults.set(continuous, forKey: Self.continuity)
            updateMonitor()
        }
    }
    @Published private(set) var topology = Topology(screens: [])
    private var trial: (setup: String, values: [String: DisplayCalibration])?
    var previewing: Bool { trial != nil }
    private var setups: [String: [String: PassageRule]]
    private var setup = ""
    private var allowed: () -> Bool = { false }
    @Published private(set) var routes: [EdgePassage] = []
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.preference)
            updateMonitor()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        continuous = defaults.bool(forKey: Self.continuity)
        calibration = (defaults.data(forKey: Self.dimensions).flatMap {
            try? JSONDecoder().decode([String: [String: DisplayCalibration]].self, from: $0)
        }) ?? [:]
        enabled = defaults.bool(forKey: Self.preference)
        setups = (defaults.data(forKey: Self.settings).flatMap {
            try? JSONDecoder().decode([String: [String: PassageRule]].self, from: $0)
        }) ?? [:]
    }

    deinit {
        activityObservers.forEach { NotificationCenter.default.removeObserver($0) }
        pointer.cancel()
        monitor?.stop()
    }

    func start(allowed: @escaping () -> Bool) {
        self.allowed = allowed
        pointer.setForeground(NSApp.isActive)
        if activityObservers.isEmpty {
            activityObservers = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [pointer] _ in
                    pointer.setForeground(name == NSApplication.didBecomeActiveNotification)
                }
            }
        }
        started = true
        refreshAvailability()
        updateMonitor()
    }

    func refreshAvailability() {
        pointer.cancel()
        motion.setAllowed(allowed())
    }

    func configure(_ topology: Topology, measurements: [String: CGSize]? = nil) {
        self.topology = topology
        sizes = measurements ?? PhysicalDisplay.measurements(topology)
        setup = topology.hardware.joined(separator: "\u{1F}")
        routes = EdgePassage.routes(topology, rules: setups[setup] ?? [:])
        let values = trial?.setup == setup ? trial?.values : calibration[setup]
        displays = PhysicalDisplay.layout(topology, sizes: sizes, adjustments: values ?? [:])
        updateMonitor()
    }

    func beginPreview(_ proposed: DisplayArrangement, moved: [String]) {
        var future = topology
        for i in future.screens.indices {
            let key = future.screens[i].id
            if let rect = proposed.frames[key] { future.screens[i].bounds = rect }
        }
        var values = calibration[setup] ?? [:]
        let next = PhysicalDisplay.layout(future, sizes: sizes, adjustments: values)
        let previousDesk = ThreeDisplayDesk(displays)
        let newDesk = ThreeDisplayDesk(next)
        if let old = previousDesk, let new = newDesk, old.left.id == new.left.id {
            // The graph used for the initial physical layout can re-root
            // when the laptop crosses halfway. Keep existing measurements.
            for display in next {
                guard let before = displays.first(where: { $0.id == display.id }) else { continue }
                var c = display.calibration
                var wanted = before.frame.origin
                if !moved.isEmpty && display.id == new.laptop.id {
                    let book = new.laptop.screen.bounds
                    let seam = new.right.screen.bounds.minX
                    if book.minX <= seam && seam <= book.maxX {
                        wanted.x = old.seam - (seam - book.minX) / book.width * before.frame.width
                    } else {
                        let anchor = book.midX < seam ? old.left : old.right
                        let ref = book.midX < seam ? new.left : new.right
                        let fraction = (book.midX - ref.screen.bounds.minX) / ref.screen.bounds.width
                        wanted.x = anchor.frame.minX + fraction * anchor.frame.width - before.frame.width / 2
                    }
                }
                if display.id == moved.last(where: { $0 != new.laptop.id }) {
                    let other = display.id == new.left.id ? old.right : old.left
                    let reference = display.id == new.left.id ? new.right : new.left
                    let a = display.screen.bounds, b = reference.screen.bounds
                    let fraction = (a.midY - b.minY) / b.height
                    wanted.y = other.frame.minY + fraction * other.frame.height - display.frame.height / 2
                    if a.maxY == b.maxY { wanted.y = other.frame.maxY - display.frame.height }
                    if a.minY == b.minY { wanted.y = other.frame.minY }
                }
                c.x += wanted.x - display.frame.minX
                c.y += wanted.y - display.frame.minY
                if c.valid { values[display.id] = c }
            }
        } else {
            for id in moved {
                values[id]?.x = 0
                values[id]?.y = 0
            }
        }
        trial = (setup, values)
    }

    func endPreview(keep: Bool) {
        if keep, let trial {
            calibration[trial.setup] = trial.values
            if let data = try? JSONEncoder().encode(calibration) { defaults.set(data, forKey: Self.dimensions) }
        }
        trial = nil
        configure(ScreenTopologyService.current())
    }

    func calibrate(_ value: DisplayCalibration, for id: String) {
        guard !previewing, displays.contains(where: { $0.id == id }), value.valid else { return }
        calibration[setup, default: [:]][id] = value
        if let data = try? JSONEncoder().encode(calibration) { defaults.set(data, forKey: Self.dimensions) }
        displays = PhysicalDisplay.layout(topology, sizes: sizes, adjustments: calibration[setup] ?? [:])
        updateMonitor()
    }

    func save(_ rule: PassageRule?, for id: String) {
        guard rule?.valid != false, routes.contains(where: { $0.id == id }) else { return }
        setups[setup, default: [:]][id] = rule
        if let data = try? JSONEncoder().encode(setups) { defaults.set(data, forKey: Self.settings) }
        routes = EdgePassage.routes(topology, rules: setups[setup] ?? [:])
        updateMonitor()
    }

    private func updateMonitor() {
        pointer.cancel()
        motion.configure(routes: routes, displays: continuous ? displays : [])
        guard started, enabled, !routes.isEmpty || (continuous && !displays.isEmpty) else {
            monitor?.stop()
            monitor = nil
            return
        }
        guard monitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        if !AppControlAccess.limitedToChosenApps {
            let tap = ActiveEventMonitor(mask: mask, transform: { [motion, pointer] type, event in
                pointer.transform(type, event, motion: motion)
            })
            tap.start()
            if tap.running {
                monitor = tap
                return
            }
        }
        // Per-application taps cannot reposition the system pointer.
        let passive = PassiveEventMonitor(mask: mask) { [weak self] event in
            guard let self, let cg = event.cgEvent,
                  let destination = self.motion.destination(cg.type, cg) else { return }
            _ = self.warp(from: cg.location, to: destination, dragging: cg.type == .leftMouseDragged)
        }
        passive.start()
        monitor = passive
    }

    private func warp(from point: CGPoint, to destination: CGPoint, dragging: Bool) -> Bool {
        guard let current = CGEvent(source: nil)?.location,
              NSEvent.pressedMouseButtons == (dragging ? 1 : 0), !NSEvent.modifierFlags.contains(.option),
              let screen = topology.screens.first(where: { $0.bounds.contains(point) }),
              screen.bounds.contains(current),
              let target = topology.screens.first(where: { $0.bounds.contains(destination) }) else { return false }
        // Carry through any movement queued before the passive monitor ran.
        let dx = current.x - point.x, dy = current.y - point.y
        let corrected = CGPoint(x: destination.x + dx, y: destination.y + dy)
        guard abs(dx) < 80, abs(dy) < 80, target.bounds.contains(corrected) else { return false }
        return PassageCursor().move(to: corrected) == .success
    }
}
