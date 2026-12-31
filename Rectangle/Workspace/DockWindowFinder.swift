import SwiftUI

private final class DockGalleryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var targetApp: NSRunningApplication?
    var model: DockGalleryModel?
    var dismiss: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let model,
           !((firstResponder as? NSTextView)?.hasMarkedText() ?? false) {
            switch event.keyCode {
            case 53: dismiss?(); return
            case 125: model.move(model.query.isEmpty ? -model.columns : 1); return
            case 126: model.move(model.query.isEmpty ? model.columns : -1); return
            case 123 where model.query.isEmpty: model.move(-1); return
            case 124 where model.query.isEmpty: model.move(1); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

struct DockHover {
    private var anchor: CGPoint?
    private var since: TimeInterval = 0
    private var fired = false
    private var switchingUntil: TimeInterval = 0
    private var retryAt: TimeInterval?
    private var retried = false

    // The Dock or a background app can briefly return an empty AX result.
    // Try once more if the user hasn't moved, clicked, or dismissed the panel.
    mutating func missed(at time: TimeInterval) {
        guard fired, !retried else { return }
        retried = true
        retryAt = time + 0.15
    }

    mutating func leftClickEnded() {
        self = Self()
    }

    // Leaving a gallery for another Dock icon must not suppress that icon.
    mutating func moved(to point: CGPoint, time: TimeInterval) {
        self = Self()
        anchor = point
        since = time
        fired = false
        switchingUntil = time + 0.4
    }

    mutating func suppress(at point: CGPoint) {
        self = Self()
        anchor = point
        fired = true
    }

    mutating func sample(_ point: CGPoint?, time: TimeInterval) -> Bool {
        guard let point else { self = Self(); return false }
        guard let anchor, hypot(point.x - anchor.x, point.y - anchor.y) < 5 else {
            retryAt = nil
            retried = false
            self.anchor = point
            since = time
            fired = false
            return false
        }
        if let retryAt, time >= retryAt {
            self.retryAt = nil
            return true
        }
        guard !fired, time - since >= (time < switchingUntil ? 0.075 : 0.25) else { return false }
        fired = true
        return true
    }
}

final class DockWindowFinder: NSObject, NSWindowDelegate {
    private static let preference = "windows.findOnDock"
    private let worker = DispatchQueue(label: "Windows.DockWindows", qos: .userInitiated)
    private let epoch = OperationEpoch()
    private var timer: Timer?
    private var clicks: Any?
    private var hover = DockHover()
    private var panel: DockGalleryPanel?
    private let peek = DockWindowPeek()
    var visiblePreview: Int? { peek.visibleID }

    static func enablePreviews() {
        guard !CGPreflightScreenCaptureAccess() else { return }
        NSApp.activate(ignoringOtherApps: true)
        if !CGRequestScreenCaptureAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
    private var bridge = CGRect.null
    private var dockBand = CGRect.null
    private var outsideSince: TimeInterval?
    private var pending: CGPoint?
    // Separate session from Layout Helper. Authorization is checked off the
    // main thread on each lookup, before constructing any preview keys.
    private lazy var previews = LayoutHelperPreviewStore { [weak self] in self?.captureAuthorized == true }
    private var captureAuthorized = false
    private var enabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.preference) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.preference) }
    }

    func menuItem() -> NSMenuItem {
        let item = NSMenuItem(title: localizedUI("Buscar janelas no Dock", "Find Windows in Dock"),
                              action: #selector(toggle), keyEquivalent: "")
        item.target = self
        item.state = enabled ? .on : .off
        return item
    }

    @objc private func toggle(_ item: NSMenuItem) {
        enabled.toggle()
        item.state = enabled ? .on : .off
        start()
    }

    func start() {
        stop()
        guard enabled, AXIsProcessTrusted() else { return }
        let poll = Timer(timeInterval: 0.09, repeats: true) { [weak self] _ in self?.sample() }
        poll.tolerance = 0.018
        timer = poll
        RunLoop.main.add(poll, forMode: .common)
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown]) {
            [weak self] event in
            guard let self else { return }
            if event.type == .leftMouseUp {
                // A click on the Dock is delivered to another process. Start
                // a new dwell even if the pointer is still on the same icon.
                if !event.modifierFlags.contains(.control) { self.hover.leftClickEnded() }
            } else {
                self.dismiss()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        dismiss()
    }

    private func dismiss(movingTo point: CGPoint? = nil) {
        epoch.invalidate()
        pending = nil
        outsideSince = nil
        captureAuthorized = false
        peek.clear()
        previews.clear()
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
        if let point {
            hover.moved(to: point, time: ProcessInfo.processInfo.systemUptime)
        } else {
            hover.suppress(at: NSEvent.mouseLocation)
        }
    }

    func windowDidResignKey(_ notification: Notification) { dismiss() }

    private func sample() {
        let p = NSEvent.mouseLocation, now = ProcessInfo.processInfo.systemUptime
        if let panel {
            guard let app = panel.targetApp, Self.canPreview(app) else {
                dismiss()
                return
            }
            if panel.frame.contains(p) {
                outsideSince = nil
                return
            }
            if bridge.contains(p) { outsideSince = nil; return }
            if outsideSince == nil { outsideSince = now }
            let alongDock = dockBand.contains(p)
            if alongDock || now - (outsideSince ?? now) > 0.18 { dismiss(movingTo: p) }
            return
        }
        if let pending {
            if hypot(p.x - pending.x, p.y - pending.y) > 8 { dismiss(movingTo: p) }
            return
        }
        guard NSEvent.pressedMouseButtons == 0,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(p) }),
              min(p.x - screen.frame.minX, screen.frame.maxX - p.x, p.y - screen.frame.minY) < 168 else {
            hover = DockHover()
            return
        }
        guard hover.sample(p, time: now) else { return }
        let point = p.screenFlipped
        let ticket = epoch.current
        pending = p
        worker.async { [weak self] in
            guard let self else { return }
            let result = self.lookup(at: point, ticket: ticket)
            DispatchQueue.main.async {
                guard self.epoch.current == ticket else { return }
                self.pending = nil
                guard NSEvent.pressedMouseButtons == 0, NSScreen.screens.contains(screen) else { return }
                guard let result, result.rect.screenFlipped.contains(NSEvent.mouseLocation),
                      !result.app.isTerminated else {
                    self.hover.missed(at: ProcessInfo.processInfo.systemUptime)
                    return
                }
                self.present(result, screen: screen)
            }
        }
    }

    struct Snapshot {
        let app: NSRunningApplication
        let rect: CGRect
        let items: [DockWindow]
        let targets: [Int: AccessibilityElement]
        let capture: Bool
    }

    // The Dock identifies an app by bundle, even when several instances run.
    // Activation can change while the background AX lookup is in flight.
    static func canPreview(_ app: NSRunningApplication,
                           frontmost: NSRunningApplication? = NSWorkspace.shared.frontmostApplication) -> Bool {
        guard !app.isTerminated, !app.isActive, let bundle = app.bundleIdentifier else { return false }
        return frontmost?.processIdentifier != app.processIdentifier && frontmost?.bundleIdentifier != bundle
    }

    // AppKit can change a standard window's subrole to AXDialog while
    // minimized. Do not discard those windows or capture transient popovers.
    static func includes(subrole: String?, minimized: Bool) -> Bool {
        minimized || subrole == "AXStandardWindow" || subrole == "AXDialog"
    }

    // Query just the hovered Dock application. Don't reuse the layout scan,
    // which intentionally excludes minimized windows and other Spaces.
    func lookup(at p: CGPoint, ticket: UInt64) -> Snapshot? {
        guard AppControlAccess.mayControl(bundleIdentifier: "com.apple.dock"),
              let dock = AccessibilityElement("com.apple.dock") else { return nil }
        dock.setMessagingTimeout(0.15)
        var raw: AXUIElement?
        guard AXUIElementCopyElementAtPosition(dock.axElement, Float(p.x), Float(p.y), &raw) == .success,
              let raw, raw.getValue(.subrole) as? String == "AXApplicationDockItem",
              let url = raw.getValue(.init(rawValue: "AXURL")) as? URL, url.isFileURL,
              let bundle = Bundle(url: url)?.bundleIdentifier,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first(where: {
                  $0.bundleURL?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath()
              }), app.processIdentifier != getpid(), Self.canPreview(app),
              AppControlAccess.mayControl(bundleIdentifier: bundle),
              Defaults.disabledApps.typedValue?.contains(bundle) != true else { return nil }
        let rect = AccessibilityElement(raw).frame
        guard !rect.isNull, rect.contains(p) else { return nil }
        let owner = AccessibilityElement(app.processIdentifier)
        owner.setMessagingTimeout(0.25)
        let capture = CGPreflightScreenCaptureAccess()
        var items = [DockWindow]()
        var targets = [Int: AccessibilityElement]()
        let windows = owner.windowElements ?? []
        for (index, window) in windows.enumerated() {
            guard epoch.current == ticket else { return nil }
            window.setMessagingTimeout(0.16)
            let minimized = window.isMinimized == true
            guard window.isWindow == true,
                  Self.includes(subrole: window.axElement.getValue(.subrole) as? String, minimized: minimized)
            else { continue }
            let name = (window.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = name.isEmpty ? localizedUI("Janela ", "Window ") + String(index + 1) : name
            var preview: LayoutHelperPreviewKey?
            if capture, let id = window.windowId, id != 0 {
                let frame = window.frame
                if !frame.isNull && !frame.isEmpty {
                    preview = LayoutHelperPreviewKey(id: id, pid: app.processIdentifier,
                                                     width: Int(frame.width), height: Int(frame.height))
                }
            }
            items.append(.init(id: index, title: title, minimized: minimized, preview: preview))
            targets[index] = window
        }
        guard !items.isEmpty else { return nil }
        return Snapshot(app: app, rect: rect, items: items, targets: targets, capture: capture)
    }

    static func restore(_ window: AccessibilityElement, app: NSRunningApplication) {
        guard !app.isTerminated, let bundle = app.bundleIdentifier,
              AppControlAccess.mayControl(bundleIdentifier: bundle), window.isWindow == true else { return }
        if app.isHidden { app.unhide() }
        if window.isMinimized == true { window.axElement.setValue(.minimized, false) }
        window.isMainWindow = true
        window.raise()
        DispatchQueue.main.async { app.activate(options: []) }
    }

    func present(_ result: Snapshot, screen: NSScreen) {
        guard Self.canPreview(result.app) else { return }
        let layout = DockGalleryLayout(icon: result.rect.screenFlipped, screen: screen.frame,
                                       visible: screen.visibleFrame, count: result.items.count)
        let viewModel = DockGalleryModel(name: result.app.localizedName ?? "", icon: result.app.icon ?? NSImage(),
                                         windows: result.items, columns: layout.columns)
        viewModel.captureAllowed = result.capture
        let view = DockWindowGallery(model: viewModel, choose: { [weak self] id in
            guard let self, let window = result.targets[id] else { return }
            self.dismiss()
            self.worker.async {
                Self.restore(window, app: result.app)
            }
        }, dismiss: { [weak self] in self?.dismiss() }, authorize: { [weak self] in
            self?.dismiss()
            Self.enablePreviews()
        })
        let w = DockGalleryPanel(contentRect: layout.frame, styleMask: [.nonactivatingPanel, .borderless],
                                 backing: .buffered, defer: false)
        viewModel.onHighlight = { [weak self, weak w, weak viewModel] item in
            guard let self, let w, let viewModel, self.panel === w, result.capture else { return }
            self.peek.select(item, gallery: w, screen: screen, model: viewModel)
        }
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        w.contentView = hosting
        w.setFrame(layout.frame, display: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.level = .popUpMenu
        w.collectionBehavior = [.transient, .fullScreenAuxiliary, .canJoinAllSpaces, .ignoresCycle]
        w.hidesOnDeactivate = false
        w.isReleasedWhenClosed = false
        w.targetApp = result.app
        w.model = viewModel
        w.dismiss = { [weak self] in self?.dismiss() }
        w.delegate = self
        panel = w
        bridge = layout.bridge
        dockBand = layout.dockBand
        // Only the nonactivating panel handles typing. No global key monitor.
        w.makeKeyAndOrderFront(nil)
        viewModel.searching = true
        if result.capture {
            captureAuthorized = true
            previews.request(result.items.compactMap(\.preview), waitForFootprint: false, deliver: { [weak viewModel] key, image in
                viewModel?.images[key] = image
            })
        }
    }
}
