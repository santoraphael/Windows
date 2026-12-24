import SwiftUI

struct RecoveryEntry: Codable {
    var bundle: String
    var frame: CGRect
    var screen: String
    var relative: FrameSpec
}

final class DrawerManager {
    private struct Drawer {
        let window: AccessibilityElement
        let entry: RecoveryEntry
        let edge: String
        let panel: NSPanel
    }
    private var drawers: [Drawer] = []
    private var observer: NSObjectProtocol?
    private let ud = UserDefaults.standard
    private unowned let model: LayoutCoordinator
    private var journal: URL { model.repository.url("drawers") }
    private var reveal: DispatchWorkItem?
    private var close: DispatchWorkItem?
    private var generation = UUID()
    private var pendingRecovery: [RecoveryEntry] = []
    let items = [
        ("stashL", localizedUI("Recolher à esquerda", "Stash left")),
        ("stashR", localizedUI("Recolher à direita", "Stash right")),
        ("stashT", localizedUI("Recolher acima", "Stash up")), ("stashB", localizedUI("Recolher abaixo", "Stash down")),
        ("stashOthers", localizedUI("Recolher exceto ativa", "Stash all but active")),
        ("reveal", localizedUI("Revelar próxima", "Reveal next")),
        ("recover", localizedUI("Recuperar todas as janelas", "Recover all windows")),
    ]
    init(_ model: LayoutCoordinator) {
        self.model = model
        if let data = try? Data(contentsOf: journal),
            let entries = try? JSONDecoder().decode([RecoveryEntry].self, from: data)
        {
            pendingRecovery = entries
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.ud.bool(forKey: "windows.drawerFocus"),
                let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                let match = self.drawers.first(where: { $0.window.pid == pid })
            else { return }
            self.release(match.window)
        }
        if !pendingRecovery.isEmpty { restoreAll() }
    }
    var enabled: Bool { ud.bool(forKey: "windows.drawer") }
    func configure() {
        if !enabled && !drawers.isEmpty { restoreAll() }
        model.extraMenu.removeAll { row in items.contains { $0.0 == row.0 } }
        model.extraMenu += enabled ? items : Array(items.suffix(1))
        model.extraKeys = model.extraMenu.map(\.0)
        model.bind()
    }
    func command(_ name: String) {
        if name == "recover" {
            restoreAll()
            return
        }
        guard enabled else { return }
        if name == "reveal" {
            if let w = drawers.first?.window { release(w) }
            return
        }
        guard let front = AccessibilityElement.getFocusedWindowElement() else { return }
        if name == "stashOthers" {
            let stamp = generation
            model.scan { [weak self] windows in
                guard let self, self.generation == stamp, self.enabled else { return }
                for w in windows {
                    if let e = self.model.inventory.elements[w.id], e != front { self.stash(e, edge: "R") }
                }
            }
        } else if name.hasPrefix("stash") {
            stash(front, edge: String(name.suffix(1)))
        }
    }
    private func persist() -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: model.repository.directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(pendingRecovery + drawers.map(\.entry)).write(to: journal, options: .atomic)
            return true
        } catch {
            model.summary = localizedUI("Não foi possível registrar a recuperação.", "Unable to save recovery data.")
            return false
        }
    }
    private func stash(_ w: AccessibilityElement, edge: String) {
        w.setMessagingTimeout(0.2)
        guard !drawers.contains(where: { $0.window == w }), w.isStandardWindow == true, w.isFullScreen != true,
            w.isMinimized == false,
            w.axElement.getValue(.modal) as? Bool != true, w.axElement.isValueSettable(.minimized) == true,
            let bundle = w.bundleIdentifier, let pid = w.pid, pid != getpid(),
            let app = NSRunningApplication(processIdentifier: pid)
        else { return }
        let rect = w.frame
        guard !rect.isNull, let screen = model.topology.containing(rect) else { return }
        let record = RecoveryEntry(
            bundle: bundle, frame: rect, screen: screen.id, relative: .capture(rect, in: screen.area))
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        let name = app.localizedName ?? bundle
        let icon = app.icon ?? NSImage(size: NSSize(width: 16, height: 16))
        panel.contentView = NSHostingView(
            rootView: Button { [weak self] in
                self?.release(w)
            } label: {
                Image(nsImage: icon).resizable().frame(width: 19, height: 19).padding(4).background(
                    .regularMaterial, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).accessibilityLabel(name).help(name).onHover { [weak self] inside in
                self?.hover(w, inside)
            })
        drawers.append(Drawer(window: w, entry: record, edge: edge, panel: panel))
        guard persist() else {
            drawers.removeLast()
            return
        }
        w.axElement.setValue(.minimized, true)
        position()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            if w.isMinimized != true { self?.release(w) }
        }
    }
    private func position() {
        var counts = [String: Int]()
        for drawer in drawers {
            guard let s = model.topology.screens.first(where: { $0.id == drawer.entry.screen }) else { continue }
            let a = s.area.insetBy(dx: 5, dy: 5)
            let key = drawer.edge + s.id
            let n = counts[key, default: 0]
            counts[key] = n + 1
            let vertical = ["L", "R"].contains(drawer.edge)
            let maxCount = max(1, Int(((vertical ? a.height : a.width) - 90) / 30))
            let along = CGFloat(n % maxCount) * 30 + 40
            let inward = CGFloat(n / maxCount) * 30
            var p = CGPoint(x: a.minX + along, y: a.minY + along)
            if vertical {
                p.x = drawer.edge == "L" ? a.minX + inward : a.maxX - 28 - inward
            } else {
                p.y = drawer.edge == "T" ? a.minY + inward : a.maxY - 28 - inward
            }
            drawer.panel.setFrame(CGRect(origin: p, size: CGSize(width: 28, height: 28)).screenFlipped, display: true)
            drawer.panel.orderFrontRegardless()
        }
    }
    private func hover(_ w: AccessibilityElement, _ inside: Bool) {
        reveal?.cancel()
        close?.cancel()
        guard !ud.bool(forKey: "windows.drawerOption") || NSEvent.modifierFlags.contains(.option) || !inside else {
            return
        }
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.drawers.contains(where: { $0.window == w }) else { return }
            if !inside && w.frame.contains(NSEvent.mouseLocation.screenFlipped) {
                self.release(w)
                return
            }
            w.axElement.setValue(.minimized, !inside)
            if inside { w.raise() }
        }
        if inside { reveal = task } else { close = task }
        let delay = ud.double(forKey: inside ? "windows.drawerOpen" : "windows.drawerClose")
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: task)
    }
    private func release(_ w: AccessibilityElement) {
        guard let i = drawers.firstIndex(where: { $0.window == w }) else { return }
        let drawer = drawers.remove(at: i)
        drawer.panel.orderOut(nil)
        restore(w, drawer.entry)
        position()
        _ = persist()
    }
    private func restore(_ w: AccessibilityElement, _ entry: RecoveryEntry) {
        w.axElement.setValue(.minimized, false)
        let t = ScreenTopologyService.current()
        guard let s = t.screens.first(where: { $0.id == entry.screen }) ?? t.screens.first else { return }
        let dest = entry.relative.frame(in: s.area)
        let before = w.frame
        if !before.isNull && !Placement.close(before, dest) {
            w.setImmediateFrame(
                dest, from: before, sizeFirst: true,
                placement: .init(screenFrame: s.area, sharedEdges: nil, constrainToScreen: true, gap: 0))
        }
    }
    func restoreAll() {
        generation = UUID()
        reveal?.cancel()
        close?.cancel()
        guard AXIsProcessTrusted(), !drawers.isEmpty || !pendingRecovery.isEmpty else { return }
        for item in drawers {
            item.panel.orderOut(nil)
            restore(item.window, item.entry)
        }
        drawers.removeAll()
        // Never guess between two minimized documents after a crash.
        pendingRecovery.removeAll { entry in
            guard let app = AccessibilityElement(entry.bundle) else { return true }
            app.setMessagingTimeout(0.2)
            let candidates = (app.windowElements ?? []).filter {
                $0.isMinimized == true && Placement.close($0.frame, entry.frame)
            }
            guard candidates.count == 1 else { return false }
            restore(candidates[0], entry)
            return true
        }
        if !pendingRecovery.isEmpty {
            model.summary = localizedUI("Confira as janelas ambíguas no Dock.", "Check ambiguous windows in the Dock.")
        }
        _ = persist()
    }
}

struct DrawerSettings: View {
    @AppStorage("windows.drawer") var enabled = false
    @AppStorage("windows.drawerFocus") var focus = false
    @AppStorage("windows.drawerOption") var option = false
    @AppStorage("windows.drawerOpen") var open = 0.35
    @AppStorage("windows.drawerClose") var close = 0.8
    var body: some View {
        Section(localizedUI("Gavetas", "Drawers")) {
            Toggle(
                localizedUI("Recolher com abas e minimização nativa", "Use tabs and native minimization"),
                isOn: $enabled
            )
            .onChange(of: enabled) { AppDelegate.instance.drawers.configure() }
            if enabled {
                Toggle(localizedUI("Exigir ⌥ ao passar o cursor", "Require ⌥ on hover"), isOn: $option)
                Toggle(localizedUI("Revelar ao ativar o app", "Reveal on app activation"), isOn: $focus)
                Slider(value: $open, in: 0.05...1.5) { Text(localizedUI("Abrir", "Open") + " · \(Int(open*1000)) ms") }
                Slider(value: $close, in: 0.05...3) {
                    Text(localizedUI("Fechar", "Close") + " · \(Int(close*1000)) ms")
                }
            }
            Button(localizedUI("Recuperar todas", "Recover all")) { AppDelegate.instance.drawers.restoreAll() }
        }
    }
}
