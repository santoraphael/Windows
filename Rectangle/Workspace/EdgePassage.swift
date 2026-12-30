import AppKit

// Global display bounds and CG event locations have their origin at the
// top left. Use the full display, including menu bar and Dock.
enum PassageSide: String, CaseIterable, Codable {
    case top, bottom, left, right
    var horizontal: Bool { self == .top || self == .bottom }
    var sign: CGFloat { self == .top || self == .left ? -1 : 1 }
    var opposite: Self {
        switch self {
        case .top: return .bottom
        case .bottom: return .top
        case .left: return .right
        case .right: return .left
        }
    }
    func normal(_ p: CGPoint) -> CGFloat { horizontal ? p.y : p.x }
    func along(_ p: CGPoint) -> CGFloat { horizontal ? p.x : p.y }
    func edge(_ r: CGRect) -> CGFloat {
        horizontal ? (self == .top ? r.minY : r.maxY) : (self == .left ? r.minX : r.maxX)
    }
    func extent(_ r: CGRect) -> ClosedRange<CGFloat> {
        horizontal ? r.minX ... r.maxX : r.minY ... r.maxY
    }
    func point(_ r: CGRect, at position: CGFloat, inset: CGFloat = 0) -> CGPoint {
        let v = edge(r) - sign * inset
        return horizontal ? CGPoint(x: position, y: v) : CGPoint(x: v, y: position)
    }
}

struct PassageRule: Codable, Equatable {
    var enabled = true
    var target: String?
    // Source fractions are relative to the blocked segment only.
    // Destination fractions are relative to the whole receiving edge.
    var start: CGFloat = 0
    var end: CGFloat = 1
    var entry: CGFloat = 0
    var exit: CGFloat = 1
    var valid: Bool {
        start >= 0 && end <= 1 && start < end && entry >= 0 && exit <= 1 && entry < exit
    }
}

struct EdgePassage: Identifiable, Equatable {
    let id: String
    let source: Monitor
    let side: PassageSide
    let blocked: ClosedRange<CGFloat>
    let neighbor: Monitor
    let destinations: [Monitor]
    var rule: PassageRule

    var target: Monitor { destinations.first { $0.id == rule.target } ?? neighbor }
    var sourceRange: ClosedRange<CGFloat> {
        let length = blocked.upperBound - blocked.lowerBound
        return (blocked.lowerBound + rule.start * length) ... (blocked.lowerBound + rule.end * length)
    }
    var targetRange: ClosedRange<CGFloat> {
        let span = side.extent(target.bounds)
        let length = span.upperBound - span.lowerBound
        return (span.lowerBound + rule.entry * length) ... (span.lowerBound + rule.exit * length)
    }
    var automatic: PassageRule {
        let span = side.extent(source.bounds)
        let length = span.upperBound - span.lowerBound
        return PassageRule(entry: (blocked.lowerBound - span.lowerBound) / length,
                           exit: (blocked.upperBound - span.lowerBound) / length)
    }

    // Project all touching neighbors onto this side. Only the complement
    // of their combined coverage can trap the pointer.
    static func routes(_ topology: Topology, rules: [String: PassageRule] = [:]) -> [Self] {
        guard topology.safe, topology.screens.count > 1 else { return [] }
        let screens = topology.ordered
        var result = [Self]()
        for source in screens {
            let r = source.bounds
            guard r.width > 0, r.height > 0 else { continue }
            for side in PassageSide.allCases {
                let span = side.extent(r)
                let touching = screens.filter {
                    $0.id != source.id && side.contact(r, $0.bounds) > 0
                }.sorted { side.extent($0.bounds).lowerBound < side.extent($1.bounds).lowerBound }
                guard !touching.isEmpty else { continue }
                var cursor = span.lowerBound
                func insert(until end: CGFloat, neighbor: Monitor, suffix: String) {
                    guard end - cursor >= 8 else { return }
                    let key = [source.id, side.rawValue, neighbor.id, suffix].joined(separator: "|")
                    var route = Self(id: key, source: source, side: side, blocked: cursor ... end,
                                     neighbor: neighbor, destinations: touching, rule: PassageRule())
                    if let rule = rules[key], rule.valid { route.rule = rule }
                    else { route.rule = route.automatic }
                    result.append(route)
                }
                for (i, neighbor) in touching.enumerated() {
                    let adjacent = side.extent(neighbor.bounds)
                    if i > 0 && adjacent.lowerBound > cursor {
                        let mid = (cursor + adjacent.lowerBound) / 2
                        insert(until: mid, neighbor: touching[i - 1], suffix: "after")
                        cursor = mid
                    }
                    insert(until: adjacent.lowerBound, neighbor: neighbor, suffix: "before")
                    cursor = max(cursor, adjacent.upperBound)
                }
                insert(until: span.upperBound, neighbor: touching[touching.count - 1], suffix: "after")
            }
        }
        return result
    }

    func matches(_ point: CGPoint) -> Bool {
        guard rule.enabled, source.bounds.contains(point),
              abs(side.normal(point) - side.edge(source.bounds)) <= 1.5 else { return false }
        let p = side.along(point)
        return p >= sourceRange.lowerBound && p < sourceRange.upperBound
    }

    func landing(from p: CGPoint, dragging: Bool) -> CGPoint {
        let a = sourceRange, b = targetRange
        let fraction = min(1, max(0, (side.along(p) - a.lowerBound) / (a.upperBound - a.lowerBound)))
        let x = b.lowerBound + fraction * (b.upperBound - b.lowerBound)
        let r = target.bounds, span = side.extent(r)
        let margin: CGFloat = dragging ? 40 : 6
        let location = min(span.upperBound - margin, max(span.lowerBound + margin, x))
        return side.opposite.point(r, at: location, inset: margin)
    }
}

struct PassagePressure {
    private var lastID: String?
    private var lastTime: TimeInterval = 0
    private var pressure: CGFloat = 0
    private var dragging = false
    private var cooldown: TimeInterval = 0

    mutating func reset() { lastID = nil; pressure = 0 }

    mutating func push(_ p: CGPoint, delta: CGPoint, time: TimeInterval, dragging: Bool,
                       routes: [EdgePassage], continuous: Bool = false) -> EdgePassage? {
        guard time >= cooldown,
              let route = routes.first(where: { $0.matches(p) }) else { reset(); return nil }
        let side = route.side
        let force = side.normal(delta) * side.sign
        guard force > 0, force >= abs(side.along(delta)) * 0.7 else { reset(); return nil }
        defer { lastTime = time }
        // Arriving at a wall never crosses it. Require continued pressure
        // from the same gesture, independent of the speed of arrival.
        guard lastID == route.id, self.dragging == dragging, time > lastTime,
              time - lastTime <= 0.16 else {
            lastID = route.id
            self.dragging = dragging
            pressure = 0
            return nil
        }
        pressure += force
        guard continuous || pressure >= 10 else { return nil }
        reset()
        cooldown = continuous ? time : time + 0.22
        return route
    }
}
