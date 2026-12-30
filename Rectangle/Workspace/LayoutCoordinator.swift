import AppKit
import MASShortcut
import SwiftUI

enum Trigger: String, CaseIterable { case connect, disconnect, wake, created, login }
final class LayoutCoordinator: NSObject, ObservableObject {
    let repository: LayoutRepository
    let inventory = WindowInventory()
    let worker = DispatchQueue(label: "local.janelinhas.layouts", qos: .userInitiated)
    let epoch = OperationEpoch()
    let events = WindowEvents()
    var observations: [NSObjectProtocol] = []
    @Published var desks: [Desk] = []
    @Published var selected: UUID?
    @Published var windows: [LiveWindow] = []
    let passages = PassageController()
    @Published var topology = Topology(screens: []) {
        didSet { passages.configure(topology) }
    }
    @Published var summary = ""
    @Published var results = [String]()
    @Published var pausedUntil = Date.distantPast { didSet { passages.refreshAvailability() } }
    @Published var conflicts = [String]()
    @Published var memory = UserDefaults.standard.bool(forKey: "windows.memory")
    @Published var arrows = UserDefaults.standard.bool(forKey: "windows.arrows")
    @Published var flags = UserDefaults.standard.integer(forKey: "windows.flags")
    @Published var triggers = Set(
        UserDefaults.standard.stringArray(forKey: "windows.triggers") ?? ["connect", "disconnect"])
    var saved: [Desk] = []
    var affinity = [UUID: UUID]()
    @Published var lastUndo: Desk?
    var sideEffects: [(AccessibilityElement, Bool)] = []
    var transitioning = false { didSet { passages.refreshAvailability() } }
    var applying = false
    var sleeping = false { didSet { passages.refreshAvailability() } }
    var settleTask: DispatchWorkItem?
    var saveTask: DispatchWorkItem?
    var creationTask: DispatchWorkItem?
    var resumeTask: DispatchWorkItem?
    var blockedFiles = Set<String>()
    var paused: Bool { pausedUntil > Date() }
    var autoEnabled: Bool { memory || desks.contains { $0.mode != .manual } }
    var selectedDesk: Desk? { desks.first { $0.id == selected } }
    var registered = [MASShortcut]()
    var machine = ArrowMachine()
    var suspended = false { didSet { passages.refreshAvailability() } }
    var flagsObserver: Any?
    var extraKeys = [String]()
    var extraMenu = [(String, String)]()
    var onEdit: () -> Void = {}
    var onExtension: (String) -> Void = { _ in }
    var onChange: () -> Void = {}
    var onStable: () -> Void = {}
    var onWindowEvent: (String) -> Void = { _ in }

    init(repository: LayoutRepository = .init()) {
        self.repository = repository
        super.init()
        if flags == 0 { flags = Int(NSEvent.ModifierFlags([.command, .control, .option]).rawValue) }
        for name in ["layouts", "memory"] where FileManager.default.fileExists(atPath: repository.url(name).path) {
            do {
                let file = try repository.read(repository.url(name))
                if name == "layouts" { desks = file.layouts } else { saved = file.layouts }
            } catch {
                blockedFiles.insert(name)
                summary = localizedUI("Arquivo inválido preservado", "Invalid file preserved") + " · " + name
            }
        }
        selected = desks.first?.id
    }

    // CoreGraphics announces the beginning before AppKit updates NSScreen.
    // Freeze the last committed snapshot without enumerating displaced windows.
    private static let reconfiguration: CGDisplayReconfigurationCallBack = { _, flags, pointer in
        guard let pointer else { return }
        let model = Unmanaged<LayoutCoordinator>.fromOpaque(pointer).takeUnretainedValue()
        if flags.contains(.beginConfigurationFlag) { model.epoch.invalidate() }
        DispatchQueue.main.async { model.transition(nil) }
    }
    private var registeredDisplayCallback = false
    deinit {
        if registeredDisplayCallback {
            CGDisplayRemoveReconfigurationCallback(Self.reconfiguration, Unmanaged.passUnretained(self).toOpaque())
        }
        for token in observations {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
            NotificationCenter.default.removeObserver(token)
        }
    }

    func start() {
        registeredDisplayCallback =
            CGDisplayRegisterReconfigurationCallback(Self.reconfiguration, Unmanaged.passUnretained(self).toOpaque())
            == .success
        topology = ScreenTopologyService.current()
        passages.start { [weak self] in
            guard let self else { return false }
            return !self.transitioning && !self.sleeping && !self.paused && !self.suspended
        }
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping (Notification) -> Void) {
            observations.append(c.addObserver(forName: n, object: nil, queue: .main, using: f))
        }
        observe(center, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in self?.transition(nil) }
        observe(workspace, NSWorkspace.willSleepNotification) { [weak self] _ in
            self?.sleeping = true
            self?.cancel()
        }
        observe(workspace, NSWorkspace.didWakeNotification) { [weak self] _ in
            self?.sleeping = false
            self?.transition(.wake)
        }
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observe(workspace, n) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                    self?.refreshObservers()
                    if n == NSWorkspace.didLaunchApplicationNotification {
                        self?.windowEvent(kAXWindowCreatedNotification)
                    }
                }
            }
        }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] _ in self?.cancelIfMoving() }
        observe(center, .shortcutRecording) { [weak self] n in
            self?.suspended = n.object as? Bool ?? false
            DispatchQueue.main.async { self?.bind() }
        }
        observe(center, .windowActionWillExecute) { [weak self] _ in self?.cancelIfMoving() }
        events.changed = { [weak self] in self?.windowEvent($0) }
        bind()
        refreshObservers()
        transition(.login)
    }

    func refreshObservers() {
        events.refresh(
            enabled: memory || (autoEnabled && triggers.contains("created"))
                || UserDefaults.standard.bool(forKey: "windows.retile"))
    }
    func settings() {
        let ud = UserDefaults.standard
        ud.set(memory, forKey: "windows.memory")
        ud.set(arrows, forKey: "windows.arrows")
        ud.set(flags, forKey: "windows.flags")
        ud.set(Array(triggers), forKey: "windows.triggers")
        refreshObservers()
        bind()
        onChange()
    }
    @discardableResult func store(_ values: [Desk], as name: String, backup: Bool = false) -> Bool {
        do {
            guard !blockedFiles.contains(name) || backup else { throw CocoaError(.fileReadCorruptFile) }
            try repository.save(LibraryFile(layouts: values), as: name, backup: backup)
            blockedFiles.remove(name)
            return true
        } catch {
            summary = localizedUI(
                "Não foi possível salvar. Confira as regras e o arquivo.", "Could not save. Check rules and file.")
            return false
        }
    }
    @discardableResult func commit(_ list: [Desk], choose: UUID?, backup: Bool = false) -> Bool {
        guard store(list, as: "layouts", backup: backup) else { return false }
        desks = list
        selected = choose
        refreshObservers()
        bind()
        summary = localizedUI("Salvo localmente", "Saved locally")
        onChange()
        return true
    }
    func put(_ desk: Desk) {
        var list = desks
        if let index = list.firstIndex(where: { $0.id == desk.id }) { list[index] = desk } else { list.append(desk) }
        commit(list, choose: desk.id)
    }
    func cancelIfMoving() { if applying { cancel() } }
    func cancel() {
        epoch.invalidate()
        saveTask?.cancel()
        creationTask?.cancel()
        settleTask?.cancel()
        applying = false
    }
    func pause() {
        cancel()
        pausedUntil = paused ? .distantPast : Date().addingTimeInterval(900)
        transitioning = false
        resumeTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            self?.pausedUntil = .distantPast
            self?.transition(nil)
        }
        resumeTask = task
        if paused { DispatchQueue.main.asyncAfter(deadline: .now() + 900, execute: task) } else { task.perform() }
    }

    var wakePending = false
    var loginPending = false
    var sawDifferentSetup = false
    func transition(_ event: Trigger?) {
        cancel()
        transitioning = true
        if event == .wake { wakePending = true }
        if event == .login { loginPending = true }
        let candidate = ScreenTopologyService.current()
        sawDifferentSetup = sawDifferentSetup || candidate != topology
        settle(candidate, event, epoch.current)
    }
    func settle(_ candidate: Topology, _ event: Trigger?, _ stamp: UInt64) {
        let task = DispatchWorkItem { [weak self] in
            guard let self, stamp == self.epoch.current, !self.sleeping else { return }
            let now = ScreenTopologyService.current()
            guard !now.screens.isEmpty, now == candidate, NSEvent.pressedMouseButtons == 0 else {
                self.settle(now, event, stamp)
                return
            }
            let old = self.topology
            let trigger: Trigger =
                self.wakePending
                ? .wake
                : self.loginPending ? .login : event ?? (now.screens.count < old.screens.count ? .disconnect : .connect)
            self.wakePending = false
            self.loginPending = false
            self.topology = now
            self.transitioning = false
            let changedDuringBurst = self.sawDifferentSetup
            self.sawDifferentSetup = false
            if !changedDuringBurst && event == nil && old == now && trigger != .wake && trigger != .login { return }
            self.onStable()
            guard !self.passages.previewing, !self.paused, self.autoEnabled else { return }
            guard now.safe else {
                self.summary = localizedUI("Identifique as telas repetidas", "Map duplicate displays")
                return
            }
            if self.triggers.contains(trigger.rawValue), let desk = self.automatic(now) {
                self.apply(desk, automatic: true)
            } else if self.memory && self.saved.allSatisfy({ $0.topology?.signature != now.signature }) {
                self.scheduleMemory()
            }
        }
        settleTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: task)
    }
    func automatic(_ t: Topology) -> Desk? {
        LayoutPlanner.profile(desks, t, memories: memory ? saved : [])
    }
    func windowEvent(_ name: String) {
        guard !passages.previewing, !transitioning, !applying, !sleeping, !paused else { return }
        onWindowEvent(name)
        if name == kAXWindowCreatedNotification, triggers.contains("created"), autoEnabled {
            creationTask?.cancel()
            let task = DispatchWorkItem { [weak self] in
                guard let self, !self.transitioning, !self.applying, !self.paused,
                    let desk = self.automatic(self.topology)
                else { return }
                self.apply(desk, automatic: true)
            }
            creationTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: task)
        } else if memory {
            scheduleMemory()
        }
    }
    func scan(titles: Bool = false, only: Set<String>? = nil, completion: @escaping ([LiveWindow]) -> Void) {
        var excludes = Defaults.disabledApps.typedValue ?? []
        if Defaults.todoMode.enabled, let bundle = Defaults.todoApplication.value { excludes.insert(bundle) }
        let ignored = excludes
        worker.async {
            let items = self.inventory.scan(titles: titles, only: only, ignoring: ignored)
            DispatchQueue.main.async { completion(items) }
        }
    }
    func refresh(titles: Bool = false) {
        scan(titles: titles) { self.windows = $0 }
    }
    func scheduleMemory() {
        saveTask?.cancel()
        let stamp = epoch.current
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.memory, !self.paused, !self.transitioning, !self.applying, !self.sleeping,
                self.epoch.current == stamp, self.topology.safe
            else { return }
            if NSEvent.pressedMouseButtons != 0 {
                self.scheduleMemory()
                return
            }
            let t = self.topology
            guard ScreenTopologyService.current() == t else {
                self.transition(nil)
                return
            }
            self.scan { items in
                guard self.epoch.current == stamp, self.memory, !items.isEmpty, t == ScreenTopologyService.current(),
                    NSEvent.pressedMouseButtons == 0
                else { return }
                var d = Desk(name: "Memory", topology: t)
                var link = [UUID: UUID]()
                for w in items {
                    if let s = w.slot(t) {
                        d.slots.append(s)
                        link[s.id] = w.id
                    }
                }
                guard !d.slots.isEmpty else { return }
                let old = self.saved.filter { $0.topology?.signature == t.signature }
                var list = self.saved.filter { $0.topology?.signature != t.signature }
                list.append(d)
                list = Array(list.suffix(32))
                if self.store(list, as: "memory") {
                    self.saved = list
                    for s in old.flatMap(\.slots) { self.affinity.removeValue(forKey: s.id) }
                    self.affinity.merge(link) { _, new in new }
                }
            }
        }
        saveTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: task)
    }
    func capture(_ items: [LiveWindow], titles: Bool = false, action: Bool = false) {
        let t = ScreenTopologyService.current()
        var d = Desk(name: action ? localizedUI("Nova zona", "New zone") : "Layout \(desks.count+1)", topology: t)
        for w in items {
            if var s = w.slot(t, titles: titles) {
                if action {
                    s.bundle = "*"
                    s.app = "*"
                    s.target = "current"
                    s.rule = .none
                    s.title = ""
                }
                d.slots.append(s)
                if !action { affinity[s.id] = w.id }
            }
        }
        if action {
            d.action = true
            d.favorite = true
            d.topology = nil
        }
        put(d)
        onEdit()
    }
    func checkAccess() -> Bool {
        guard AXIsProcessTrusted() else {
            summary = localizedUI(
                "Autorize Windows em Privacidade e Segurança e reabra o app.",
                "Allow Windows in Privacy & Security and reopen the app.")
            return false
        }
        return true
    }
    func apply(
        _ d: Desk, automatic: Bool = false, target: AccessibilityElement? = nil, undo: Bool = false,
        strict: Bool = false
    ) {
        guard checkAccess(), !transitioning, !sleeping, !d.slots.isEmpty || undo, !automatic || !paused else { return }
        if d.action == true && target == nil {
            guard let front = AccessibilityElement.getFrontWindowElement() else { return }
            apply(d, target: front)
            return
        }
        cancel()
        applying = true
        let stamp = epoch.current
        let t = ScreenTopologyService.current()
        guard !t.screens.isEmpty, !automatic || t == topology else {
            transition(nil)
            return
        }
        summary = localizedUI("Localizando janelas…", "Finding windows…")
        let bundles = Set(d.slots.map(\.bundle)).subtracting(["*"])
        let includeOnly = target?.bundleIdentifier.map { Set([$0]) }
        let selection =
            includeOnly ?? (d.others == .keep && !d.slots.contains(where: { $0.bundle == "*" }) ? bundles : nil)
        if d.launch && !undo {
            for id in bundles where NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = false
                    NSWorkspace.shared.openApplication(at: url, configuration: config)
                }
            }
        }
        var excludes = Defaults.disabledApps.typedValue ?? []
        if Defaults.todoMode.enabled, let bundle = Defaults.todoApplication.value { excludes.insert(bundle) }
        let ignored = excludes
        let link = affinity
        let deadline = Date().addingTimeInterval(d.launch ? 6 : (automatic ? 1.15 : 0))
        let focus = NSWorkspace.shared.frontmostApplication
        let previous = undo ? sideEffects : []
        worker.async {
            for (element, hidden) in previous where self.epoch.current == stamp {
                if hidden, let pid = element.pid {
                    NSRunningApplication(processIdentifier: pid)?.unhide()
                } else {
                    element.axElement.setValue(.minimized, false)
                }
            }
            var list = [LiveWindow]()
            var plan = LayoutPlan()
            repeat {
                guard stamp == self.epoch.current else { return }
                list = self.inventory.scan(
                    titles: d.slots.contains { $0.rule != .none },
                    only: selection, ignoring: ignored)
                let filtered = list.filter { target == nil || self.inventory.elements[$0.id] == target }
                let pinned = Set(d.slots.compactMap { link[$0.id] })
                plan = LayoutPlanner.plan(
                    d, t, undo || strict ? filtered.filter { pinned.contains($0.id) } : filtered, affinity: link)
                if plan.missing.isEmpty || Date() >= deadline { break }
                Thread.sleep(forTimeInterval: 0.25)
            } while true
            let cancelled = {
                self.epoch.current != stamp || CGEventSource.buttonState(.combinedSessionState, button: .left)
                    || !AXIsProcessTrusted()
            }
            let report = LayoutExecutor.run(plan, cancelled: cancelled, write: self.inventory.write)
            var changes: [(AccessibilityElement, Bool)] = []
            let matches = Set(plan.moves.map { $0.window.id })
            let apps = Set(plan.moves.map { $0.window.bundle })
            if !matches.isEmpty && !cancelled() {
                for w in list where d.others != .keep && !matches.contains(w.id) {
                    guard !cancelled(), let e = self.inventory.elements[w.id] else { break }
                    if d.others == .hide {
                        if !apps.contains(w.bundle), let pid = e.pid,
                            NSRunningApplication(processIdentifier: pid)?.hide() == true
                        {
                            changes.append((e, true))
                        }
                    } else if e.axElement.isValueSettable(.minimized) == true {
                        e.axElement.setValue(.minimized, true)
                        changes.append((e, false))
                    }
                }
                if d.raise {
                    for m in plan.moves.reversed() where !cancelled() { self.inventory.elements[m.window.id]?.raise() }
                }
            }
            let final = plan
            let effects = changes
            DispatchQueue.main.async {
                guard stamp == self.epoch.current else { return }
                self.applying = false
                if d.raise && !automatic && NSWorkspace.shared.frontmostApplication == focus { focus?.activate() }
                self.finish(d, t, final, report, effects, undo: undo)
                if automatic && report.results.contains(where: { $0.1 == .cancelled }) {
                    self.transition(.connect)
                }
            }
        }
    }

    func finish(
        _ d: Desk, _ t: Topology, _ plan: LayoutPlan, _ report: ExecutionReport,
        _ effects: [(AccessibilityElement, Bool)], undo: Bool
    ) {
        var back = Desk(name: "Undo", topology: t)
        for m in plan.moves where d.slots.first(where: { $0.id == m.slot })?.remaining != true {
            affinity[m.slot] = m.window.id
        }
        for m in report.moved {
            if let s = m.window.slot(t) {
                back.slots.append(s)
                affinity[s.id] = m.window.id
            }
        }
        if !undo && (!back.slots.isEmpty || !effects.isEmpty) {
            lastUndo = back
            sideEffects = effects
        }
        let keep = Set((desks + saved + [lastUndo].compactMap { $0 }).flatMap { $0.slots.map(\.id) })
        affinity = affinity.filter { keep.contains($0.key) }
        results = report.results.map { id, outcome in
            let number = (d.slots.firstIndex { $0.id == id } ?? 0) + 1
            return "#\(number) · \(outcome.label)"
        }
        summary =
            "\(report.moved.count) " + localizedUI("movidas", "moved") + " · \(plan.missing.count) "
            + localizedUI("ausentes", "missing")
        if memory && plan.missing.isEmpty && !report.moved.isEmpty { scheduleMemory() }
    }
    func undo() {
        guard let back = lastUndo, !transitioning else { return }
        lastUndo = nil
        apply(back, undo: true)
        sideEffects = []
    }
}
