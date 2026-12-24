import AppKit
import MASShortcut

extension LayoutCoordinator {
    var commands: [(String, String)] {
        [
            ("save", localizedUI("Salvar disposição atual", "Save current layout")),
            ("undo", localizedUI("Desfazer layout", "Undo layout")),
            ("cycle", localizedUI("Alternar layouts", "Cycle layouts")),
            ("zoom", localizedUI("Maximizar ou restaurar", "Maximize or restore")),
            ("next", localizedUI("Próxima tela proporcional", "Next proportional display")),
            ("previous", localizedUI("Tela anterior proporcional", "Previous proportional display")),
        ]
    }
    var allKeys: [String] { commands.map(\.0) + extraKeys + desks.map { $0.id.uuidString } }
    func bind() {
        guard let monitor = MASShortcutMonitor.shared() else { return }
        for key in registered { monitor.unregisterShortcut(key) }
        registered.removeAll()
        conflicts.removeAll()
        if let flagsObserver {
            NSEvent.removeMonitor(flagsObserver)
            self.flagsObserver = nil
        }
        guard !suspended, AXIsProcessTrusted() else { return }
        func register(_ shortcut: MASShortcut, _ action: @escaping () -> Void) {
            let conflict = AppShortcutConflict.conflict(for: shortcut, ignoringDefaultsKey: "")
            if conflict != nil || monitor.isShortcutRegistered(shortcut)
                || !monitor.register(
                    shortcut,
                    withAction: {
                        guard !ApplicationToggle.shortcutsDisabled, !MissionControl.isActive, AXIsProcessTrusted()
                        else { return }
                        action()
                    })
            {
                conflicts.append(
                    Shortcut(masShortcut: shortcut).displayString() + " · "
                        + (conflict?.shortcutName ?? localizedUI("ocupado", "taken")))
            } else {
                registered.append(shortcut)
            }
        }
        for name in allKeys {
            if let shortcut = ShortcutCycle.shortcut(forDefaultsKey: "windows." + name) {
                register(shortcut) { [weak self] in self?.performCommand(name) }
            }
        }
        guard arrows else { return }
        guard [0x1c0000, 0xc0000, 0xe0000, 0x1a0000].contains(flags) else { return }
        let mods = NSEvent.ModifierFlags(rawValue: UInt(flags))
        for code in 123...126 {
            register(MASShortcut(keyCode: code, modifierFlags: mods)) { [weak self] in
                guard let self, let element = AccessibilityElement.getFocusedWindowElement() else { return }
                let defaults = UserDefaults.standard
                let policy = ArrowPolicy(rawValue: defaults.string(forKey: "windows.repeat") ?? "") ?? .cycle
                if let action = self.machine.step(
                    code, window: "\(element.pid ?? 0)-\(CFHash(element.axElement))",
                    time: ProcessInfo.processInfo.systemUptime, policy: policy,
                    corners: !defaults.bool(forKey: "windows.noCorners"), timeout: 1.6)
                {
                    action.post()
                }
            }
        }
        if UserDefaults.standard.bool(forKey: "windows.reset") {
            flagsObserver = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
                if !e.modifierFlags.isSuperset(of: mods) { self?.machine = ArrowMachine() }
            }
        }
    }

    func performCommand(_ key: String) {
        guard checkAccess() else { return }
        if key.hasPrefix("stock-"), let action = WindowAction.active.first(where: { "stock-" + $0.name == key }) {
            action.postMenu()
            return
        }
        switch key {
        case "save": scan { if !$0.isEmpty { self.capture($0) } }
        case "edit": onEdit()
        case "pause": pause()
        case "undo": undo()
        case "cycle":
            let layouts = desks.filter { $0.action != true }
            guard !layouts.isEmpty else { return }
            let index = layouts.firstIndex(where: { $0.id == selected }) ?? -1
            let next = layouts[(index + 1) % layouts.count]
            selected = next.id
            apply(next)
        case "zoom":
            guard let e = AccessibilityElement.getFocusedWindowElement(),
                let s = ScreenTopologyService.current().containing(e.frame)
            else { return }
            (Placement.close(e.frame, s.area) ? WindowAction.restore : .maximize).post()
        case "next", "previous":
            guard let e = AccessibilityElement.getFocusedWindowElement() else { return }
            let t = ScreenTopologyService.current()
            let skip = UserDefaults.standard.stringArray(forKey: "windows.skip") ?? []
            let screens = t.ordered
            guard let current = t.containing(e.frame), let i = screens.firstIndex(of: current) else { return }
            for offset in 1..<screens.count {
                let dest = screens[(i + (key == "next" ? offset : screens.count - offset)) % screens.count]
                if skip.contains(dest.id) { continue }
                var spec = FrameSpec.capture(e.frame, in: current.area)
                if UserDefaults.standard.bool(forKey: "windows.center") {
                    spec.anchor = 4
                    spec.x = 0
                    spec.y = 0
                }
                apply(Desk(name: key, slots: [Slot(bundle: "*", app: "*", target: dest.id, frame: spec)]), target: e)
                break
            }
        default:
            if let d = desks.first(where: { $0.id.uuidString == key }) {
                selected = d.id
                if d.action == true { onExtension(key) } else { apply(d) }
            } else {
                onExtension(key)
            }
        }
    }

    @objc private func invoke(_ item: NSMenuItem) {
        if let key = item.representedObject as? String { performCommand(key) }
    }
    func menu(quick: Bool = false) -> NSMenu {
        let menu = NSMenu(title: "Windows")
        func item(_ key: String, _ name: String, _ image: String? = nil) {
            let button = menu.addItem(withTitle: name, action: #selector(invoke(_:)), keyEquivalent: "")
            button.representedObject = key
            button.target = self
            if let image { button.image = NSImage(systemSymbolName: image, accessibilityDescription: nil) }
        }
        if !quick {
            item("edit", localizedUI("Editar layouts…", "Edit layouts…"), "slider.horizontal.3")
            item(
                "pause", paused ? localizedUI("Retomar", "Resume") : localizedUI("Pausar 15 min", "Pause 15 min"),
                "pause.circle")
            for (key, title) in commands { item(key, title) }
            menu.addItem(.separator())
        }
        if quick, UserDefaults.standard.bool(forKey: "windows.menuCustom") {
            for name in UserDefaults.standard.stringArray(forKey: "windows.favorites") ?? [] {
                if let action = WindowAction.active.first(where: { $0.name == name }) {
                    item("stock-" + name, action.displayName ?? name)
                }
            }
        }
        for d in desks where d.hidden != true && (!quick || d.action != true || d.favorite == true) {
            item(d.id.uuidString, d.name, d.icon)
        }
        if !quick {
            for (key, title) in extraMenu { item(key, title) }
        }
        return menu
    }
}
