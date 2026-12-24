import AppKit

func localizedUI(_ pt: String, _ en: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("pt") == true ? pt : en
}

// All persisted coordinates use AX orientation, in logical points or percent.
struct Monitor: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var bounds: CGRect
    var area: CGRect
    var builtIn = false
    var scale: CGFloat = 1
    var angle: Int = 0
    var ambiguous = false
    var label: String { "\(name) · \(Int(bounds.width))×\(Int(bounds.height))" }
}

struct Topology: Codable, Equatable {
    var screens: [Monitor]  // primary first
    var ordered: [Monitor] {
        screens.sorted { ($0.bounds.minX, $0.bounds.minY, $0.id) < ($1.bounds.minX, $1.bounds.minY, $1.id) }
    }
    var hardware: [String] { screens.map(\.id).sorted() }
    var safe: Bool {
        !screens.isEmpty && !screens.contains { $0.ambiguous || $0.area.isEmpty }
            && Set(hardware).count == screens.count
    }
    var signature: String {
        screens.map { s in
            let b = s.bounds
            return "\(s.id):\(Int(b.minX)),\(Int(b.minY)),\(Int(b.width)),\(Int(b.height)),\(s.scale),\(s.angle)"
        }.joined(separator: "|")
    }
    func containing(_ rect: CGRect) -> Monitor? {
        func overlap(_ s: Monitor) -> CGFloat {
            let r = rect.intersection(s.bounds)
            return r.isNull ? 0 : r.width * r.height
        }
        return screens.max { overlap($0) < overlap($1) }
    }
    func target(_ key: String, from rect: CGRect) -> Monitor? {
        let list = ordered
        switch key {
        case "primary": return screens.first
        case "internal": return screens.first(where: \.builtIn)
        case "current": return containing(rect)
        case "next", "previous":
            guard let current = containing(rect), let i = list.firstIndex(of: current) else { return nil }
            return list[(i + (key == "next" ? 1 : list.count - 1)) % list.count]
        default:
            if key.hasPrefix("index:"), let i = Int(key.dropFirst(6)), list.indices.contains(i) { return list[i] }
            let externals = list.filter { !$0.builtIn }
            if key.hasPrefix("external:"), let i = Int(key.dropFirst(9)), externals.indices.contains(i) {
                return externals[i]
            }
            return screens.first { $0.id == key }
        }
    }
}

struct FrameSpec: Codable, Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var w: CGFloat = 50
    var h: CGFloat = 100
    var points = false
    var anchor = 0  // 3 × 3, top left first
    var keepWidth = false
    var keepHeight = false

    static func capture(_ r: CGRect, in a: CGRect, points: Bool = false) -> Self {
        let sx = points ? 1 : a.width / 100
        let sy = points ? 1 : a.height / 100
        return Self(
            x: (r.minX - a.minX) / sx, y: (r.minY - a.minY) / sy, w: r.width / sx, h: r.height / sy, points: points)
    }

    func frame(in a: CGRect, original: CGRect = .zero) -> CGRect {
        let sx = points ? 1 : a.width / 100
        let sy = points ? 1 : a.height / 100
        let width = min(a.width, max(1, keepWidth && original.width > 0 ? original.width : w * sx))
        let height = min(a.height, max(1, keepHeight && original.height > 0 ? original.height : h * sy))
        let left = a.minX + x * sx + (a.width - width) * CGFloat(anchor % 3) / 2
        let top = a.minY + y * sy + (a.height - height) * CGFloat(anchor / 3) / 2
        let l = max(a.minX, min(a.maxX - width, left))
        let t = max(a.minY, min(a.maxY - height, top))
        return CGRect(
            x: l.rounded(), y: t.rounded(), width: max(1, (l + width).rounded() - l.rounded()),
            height: max(1, (t + height).rounded() - t.rounded()))
    }
    var valid: Bool {
        (0...8).contains(anchor) && w > 0 && h > 0 && [x, y, w, h].allSatisfy { $0.isFinite && abs($0) <= 100000 }
    }
}

enum TitleRule: String, Codable, CaseIterable { case none, exact, contains, regex, similar }
enum ProfileMode: String, Codable, CaseIterable { case manual, exact, compatible, fallback }
enum Others: String, Codable, CaseIterable { case keep, hide, minimize }

struct Slot: Codable, Identifiable {
    var id = UUID()
    var bundle: String
    var app: String
    var target = "primary"
    var frame = FrameSpec()
    var title = ""
    var rule = TitleRule.none
    var remaining = false
    var order = 0
    var variant: [String: FrameSpec]? = nil

    var valid: Bool {
        guard !bundle.isEmpty, bundle.count <= 255, frame.valid, title.count <= 512,
            variant?.values.allSatisfy(\.valid) != false, rule == .none || !title.isEmpty
        else { return false }
        if rule == .regex { return (try? NSRegularExpression(pattern: title)) != nil }
        return true
    }
    func resolved(_ display: Monitor) -> FrameSpec {
        let a = display.area
        return variant?[display.id] ?? variant?["\(Int(display.bounds.width))x\(Int(display.bounds.height))"]
            ?? variant?[a.width > a.height ? "landscape" : "portrait"] ?? frame
    }
    func accepts(_ window: LiveWindow) -> Bool {
        guard bundle == "*" || window.bundle == bundle else { return false }
        switch rule {
        case .none: return true
        case .exact: return title == window.title
        case .contains: return !title.isEmpty && window.title.localizedCaseInsensitiveContains(title)
        case .regex:
            guard !title.isEmpty, let re = try? NSRegularExpression(pattern: title) else { return false }
            let text = String(window.title.prefix(512))
            return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        case .similar:
            let a = Set(title.lowercased().split(whereSeparator: \.isWhitespace))
            let b = Set(window.title.lowercased().split(whereSeparator: \.isWhitespace))
            return !a.isEmpty && a.intersection(b).count * 3 >= a.union(b).count * 2
        }
    }
}

struct Desk: Codable, Identifiable {
    var id = UUID()
    var name: String
    var icon = "rectangle.3.group"
    var slots = [Slot]()
    var topology: Topology?
    var mode = ProfileMode.manual
    var launch = false
    var raise = false
    var others = Others.keep
    var action: Bool? = nil
    var favorite: Bool? = nil
    var sequence: [String]? = nil
    var zone: Bool? = nil
    var hidden: Bool? = nil

    func copy() -> Self {
        var d = self
        d.id = UUID()
        d.name += " +"
        d.mode = .manual
        for i in d.slots.indices { d.slots[i].id = UUID() }
        return d
    }
}

struct LiveWindow: Identifiable {
    let id: UUID  // only retained for the lifetime of the corresponding AX element
    var bundle: String
    var app: String
    var rect: CGRect
    var order: Int
    var title = ""
    var minimum = CGSize.zero
    var resizable = true
    func slot(_ topology: Topology, titles: Bool = false) -> Slot? {
        guard let s = topology.containing(rect), !s.area.isEmpty else { return nil }
        return Slot(
            bundle: bundle, app: app, target: s.id, frame: .capture(rect, in: s.area),
            title: titles ? title : "", rule: titles && !title.isEmpty ? .exact : .none, order: order)
    }
}

struct Placement {
    let slot: UUID
    let window: LiveWindow
    let frame: CGRect
    let screen: Monitor
    var equivalent: Bool { Self.close(window.rect, frame) }
    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && abs(a.width - b.width) <= 1
            && abs(a.height - b.height) <= 1
    }
}

struct LayoutPlan {
    var moves: [Placement] = []
    var missing: [UUID] = []
}

enum LayoutPlanner {
    static func profile(_ list: [Desk], _ t: Topology, memories: [Desk]) -> Desk? {
        guard t.safe else { return nil }
        let profiles = list.filter { $0.action != true && $0.mode != .manual }
        return profiles.first { $0.mode == .exact && $0.topology?.signature == t.signature }
            ?? profiles.first { $0.mode == .compatible && $0.topology?.hardware == t.hardware }
            ?? memories.last { $0.topology?.signature == t.signature }
            ?? memories.last { $0.topology?.hardware == t.hardware }
            ?? profiles.first { $0.mode == .fallback }
    }

    static func plan(_ d: Desk, _ t: Topology, _ inventory: [LiveWindow], affinity: [UUID: UUID] = [:]) -> LayoutPlan {
        var plan = LayoutPlan()
        var used = Set<UUID>()
        // Narrow selectors precede wildcard and collect-all rules. Reserve living
        // occupants so an earlier vacant slot cannot steal a later occupant.
        let slots = d.slots.enumerated().sorted {
            func rank(_ s: Slot) -> Int {
                (s.remaining ? 16 : 0) + (s.bundle == "*" ? 8 : 0) + (s.rule == .none ? 4 : 0)
                    + (affinity[s.id] == nil ? 1 : 0)
            }
            return (rank($0.element), $0.offset) < (rank($1.element), $1.offset)
        }.map(\.element)
        let reserved = Set(
            slots.compactMap { slot in inventory.first { affinity[slot.id] == $0.id && slot.accepts($0) }?.id })
        for s in slots {
            var candidates = [(move: Placement, cost: CGFloat)]()
            for w in inventory
            where !used.contains(w.id) && (!reserved.contains(w.id) || affinity[s.id] == w.id) && s.accepts(w) {
                guard let display = t.target(s.target, from: w.rect) ?? t.screens.first else { continue }
                let a = display.area
                let spec = s.resolved(display)
                let r = spec.frame(in: a, original: w.rect)
                let distance = hypot(w.rect.midX - r.midX, w.rect.midY - r.midY)
                let cost: CGFloat =
                    affinity[s.id] == w.id ? -1 : distance + abs(CGFloat(w.order) - CGFloat(s.order)) * 0.01
                candidates.append((Placement(slot: s.id, window: w, frame: r, screen: display), cost))
            }
            candidates.sort {
                if $0.cost != $1.cost { return $0.cost < $1.cost }
                let a = $0.move.window
                let b = $1.move.window
                return (a.title, a.order, a.id.uuidString) < (b.title, b.order, b.id.uuidString)
            }
            if candidates.isEmpty { plan.missing.append(s.id) }
            for candidate in candidates.prefix(s.remaining ? candidates.count : 1) {
                used.insert(candidate.move.window.id)
                plan.moves.append(candidate.move)
            }
        }
        return plan
    }
}
