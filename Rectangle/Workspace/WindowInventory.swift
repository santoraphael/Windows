import AppKit

enum ScreenTopologyService {
    static func identity(_ s: NSScreen) -> String {
        let id = CGDirectDisplayID((s.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0)
        if CGDisplayIsBuiltin(id) != 0 { return "builtIn" }
        let serial = CGDisplaySerialNumber(id)
        let hardware = "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))"
        return serial > 0 ? "\(hardware)-\(serial)" : "\(hardware)-\(s.localizedName)"
    }

    static func current() -> Topology {
        let screens =
            [NSScreen.screens.first].compactMap { $0 }
            + NSScreen.screens.dropFirst().sorted {
                ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY)
            }
        let aliases = UserDefaults.standard.dictionary(forKey: "windows.alias") as? [String: String] ?? [:]
        let ordered = screens.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
        return Topology(
            screens: screens.map { screen in
                let number = (screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
                let base = identity(screen)
                let matches = ordered.filter { identity($0) == base }
                let index = matches.firstIndex(of: screen) ?? 0
                let alias = aliases["\(base)#\(index)"] ?? ""
                let ambiguous = matches.count > 1 && alias.isEmpty
                let key = alias.isEmpty ? (ambiguous ? "\(base)#\(index)" : base) : "mapped:" + alias
                let visible = screen.adjustedVisibleFrame().intersection(screen.visibleFrame)
                return Monitor(
                    id: key, name: screen.localizedName, bounds: screen.frame.screenFlipped,
                    area: (visible.isEmpty ? screen.visibleFrame : visible).screenFlipped,
                    builtIn: CGDisplayIsBuiltin(number) != 0, scale: screen.backingScaleFactor,
                    angle: Int(CGDisplayRotation(number)), ambiguous: ambiguous)
            })
    }
}

// Accessed only on the serial layout queue. The CG list is a visibility filter,
// never an image source. No private AX window number is necessary.
final class WindowInventory {
    private var ids: [AccessibilityElement: UUID] = [:]
    private let access = NSLock()
    private var latest: [UUID: AccessibilityElement] = [:]
    var elements: [UUID: AccessibilityElement] { access.withLock { latest } }

    func scan(titles: Bool, only: Set<String>? = nil, ignoring: Set<String> = []) -> [LiveWindow] {
        guard AXIsProcessTrusted(),
            let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
                as? [[String: Any]]
        else { return [] }
        var visible = [pid_t: [CGRect]]()
        var pids = [pid_t]()
        for info in infos {
            guard let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != getpid(),
                info[kCGWindowLayer as String] as? Int == 0, (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                let bounds = info[kCGWindowBounds as String] as? [String: Any],
                let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), !rect.isEmpty
            else { continue }
            if visible[pid] == nil { pids.append(pid) }
            visible[pid, default: []].append(rect)
        }
        var results = [LiveWindow]()
        var live = [UUID: AccessibilityElement]()
        var next = [AccessibilityElement: UUID]()
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid), let bundle = app.bundleIdentifier,
                app.activationPolicy == .regular, !app.isHidden, !ignoring.contains(bundle),
                only?.contains(bundle) != false, AppControlAccess.mayControl(bundleIdentifier: bundle)
            else { continue }
            let owner = AccessibilityElement(pid)
            owner.setMessagingTimeout(0.25)
            for (order, element) in (owner.windowElements ?? []).enumerated() {
                element.setMessagingTimeout(0.25)
                guard element.isStandardWindow == true, element.isFullScreen != true, element.isMinimized != true,
                    element.axElement.getValue(.modal) as? Bool != true,
                    element.axElement.isValueSettable(.position) == true
                else { continue }
                let rect = element.frame
                guard !rect.isNull, !rect.isEmpty,
                    let i = visible[pid]?.firstIndex(where: { Placement.close($0, rect) })
                else { continue }
                visible[pid]?.remove(at: i)
                let id = ids[element] ?? UUID()
                live[id] = element
                next[element] = id
                results.append(
                    LiveWindow(
                        id: id, bundle: bundle, app: app.localizedName ?? bundle, rect: rect, order: order,
                        title: titles ? String((element.title ?? "").prefix(512)) : "",
                        minimum: element.minimumSize ?? .zero,
                        resizable: element.axElement.isValueSettable(.size) == true))
            }
        }
        // Keep identities across brief Space/display transitions and filtered scans.
        if ids.count > 2048 { ids = [:] }
        ids.merge(next) { _, new in new }
        access.withLock { latest = live }
        return results
    }

    func write(_ m: Placement) -> CGRect? {
        guard let element = elements[m.window.id], element.isFullScreen != true, element.isMinimized != true,
            element.axElement.getValue(.modal) as? Bool != true
        else { return nil }
        let before = element.frame
        guard !before.isNull else { return nil }
        let placement = ImmediateWindowPlacement(
            screenFrame: m.screen.area, sharedEdges: nil, constrainToScreen: true, gap: 0)
        element.setImmediateFrame(m.frame, from: before, sizeFirst: true, placement: placement)
        let result = element.frame
        return result.isNull ? nil : result
    }
}

// The event callback never publishes geometry until AppKit has stopped changing it.
final class OperationEpoch {
    private let lock = NSLock()
    private var value: UInt64 = 0
    @discardableResult func invalidate() -> UInt64 {
        lock.withLock {
            value &+= 1
            return value
        }
    }
    var current: UInt64 { lock.withLock { value } }
}

final class WindowEvents {
    var changed: (String) -> Void = { _ in }
    private var tokens = [pid_t: AXObserver]()
    private let queue = DispatchQueue(label: "local.janelinhas.events", qos: .utility)
    private var pending = Set<pid_t>()
    private let names = [
        kAXWindowCreatedNotification, kAXMovedNotification, kAXResizedNotification,
        kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]
    func refresh(enabled: Bool) {
        let apps =
            enabled
            ? NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular && $0.processIdentifier != getpid()
                    && AppControlAccess.mayControl(bundleIdentifier: $0.bundleIdentifier ?? "")
            } : []
        let active = Set(apps.map(\.processIdentifier))
        for (pid, token) in tokens where !active.contains(pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(token), .commonModes)
            tokens.removeValue(forKey: pid)
        }
        pending.formIntersection(active)
        for pid in active where tokens[pid] == nil && !pending.contains(pid) {
            pending.insert(pid)
            queue.async { [weak self] in
                guard let self else { return }
                var observer: AXObserver?
                let callback: AXObserverCallback = { _, _, name, info in
                    guard let info else { return }
                    Unmanaged<WindowEvents>.fromOpaque(info).takeUnretainedValue().changed(name as String)
                }
                AXObserverCreate(pid, callback, &observer)
                if let observer {
                    let app = AXUIElementCreateApplication(pid)
                    AXUIElementSetMessagingTimeout(app, 0.25)
                    for name in self.names {
                        AXObserverAddNotification(
                            observer, app, name as CFString, Unmanaged.passUnretained(self).toOpaque())
                    }
                }
                let attached = observer
                DispatchQueue.main.async {
                    guard self.pending.remove(pid) != nil, let attached else { return }
                    self.tokens[pid] = attached
                    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(attached), .commonModes)
                }
            }
        }
    }
}
