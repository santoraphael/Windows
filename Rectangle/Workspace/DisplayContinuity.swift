import AppKit

// Measurements refer to the active panel, excluding the bezel. Offsets are
// in millimetres, independent of the current macOS resolution or scale.
struct DisplayCalibration: Codable, Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var valid: Bool { abs(x) <= 3000 && abs(y) <= 3000 && (0.3 ... 3).contains(scale) }
}

struct PhysicalDisplay: Identifiable {
    var id: String { screen.id }
    let screen: Monitor
    let size: CGSize
    let calibration: DisplayCalibration
    var frame: CGRect

    static func measurements(_ topology: Topology) -> [String: CGSize] {
        var sizes = [String: CGSize]()
        for screen in NSScreen.screens {
            guard let n = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber else { continue }
            var size = CGDisplayScreenSize(n.uint32Value)
            let bounds = screen.frame.screenFlipped
            if (size.width > size.height) != (bounds.width > bounds.height) {
                size = CGSize(width: size.height, height: size.width)
            }
            if let monitor = topology.screens.first(where: { $0.bounds == bounds }) {
                sizes[monitor.id] = size
            }
        }
        return sizes
    }

    static func layout(_ topology: Topology, sizes: [String: CGSize],
                       adjustments: [String: DisplayCalibration]) -> [Self] {
        guard topology.safe, topology.screens.count > 1 else { return [] }
        var remaining = topology.ordered.compactMap { screen -> Self? in
            guard let size = sizes[screen.id], size.width > 0, size.height > 0 else { return nil }
            let c = adjustments[screen.id] ?? DisplayCalibration()
            guard c.valid else { return nil }
            return Self(screen: screen, size: size, calibration: c,
                        frame: CGRect(x: 0, y: 0, width: size.width * c.scale, height: size.height * c.scale))
        }
        guard remaining.count == topology.screens.count else { return [] }
        // Start at the largest desktop. Prefer the longest shared edge
        // when a monitor borders more than one other display.
        remaining.sort { $0.screen.bounds.width * $0.screen.bounds.height > $1.screen.bounds.width * $1.screen.bounds.height }
        var placed = [remaining.removeFirst()]
        while !remaining.isEmpty {
            var best: (index: Int, origin: CGPoint, overlap: CGFloat)?
            for a in placed {
                for (index, b) in remaining.enumerated() {
                    for side in PassageSide.allCases {
                        let overlap = side.contact(a.screen.bounds, b.screen.bounds)
                        guard overlap > (best?.overlap ?? 0) else { continue }
                        let length = side.horizontal ? b.frame.width : b.frame.height
                        let depth = side.horizontal ? b.frame.height : b.frame.width
                        let span = side.extent(a.frame)
                        let start = (span.lowerBound + span.upperBound - length) / 2
                        let origin = side.point(a.frame, at: start, inset: side.sign < 0 ? -depth : 0)
                        best = (index, origin, overlap)
                    }
                }
            }
            guard let best else { return [] }
            var next = remaining.remove(at: best.index)
            next.frame.origin = best.origin
            placed.append(next)
        }
        return placed.map { display in
            var result = display
            result.frame = display.frame.offsetBy(dx: display.calibration.x, dy: display.calibration.y)
            return result
        }
    }

    func millimeters(_ side: PassageSide, at point: CGPoint) -> CGFloat {
        let span = side.extent(screen.bounds), physical = side.extent(frame)
        let fraction = (side.along(point) - span.lowerBound) / (span.upperBound - span.lowerBound)
        return physical.lowerBound + fraction * (physical.upperBound - physical.lowerBound)
    }

    func coordinate(_ side: PassageSide, mm: CGFloat) -> CGFloat {
        let span = side.extent(screen.bounds), physical = side.extent(frame)
        let fraction = (mm - physical.lowerBound) / (physical.upperBound - physical.lowerBound)
        return span.lowerBound + fraction * (span.upperBound - span.lowerBound)
    }
}

extension PassageSide {
    func contact(_ a: CGRect, _ b: CGRect) -> CGFloat {
        guard abs(edge(a) - opposite.edge(b)) < 0.5 else { return 0 }
        let lhs = extent(a), rhs = extent(b)
        return max(0, min(lhs.upperBound, rhs.upperBound) - max(lhs.lowerBound, rhs.lowerBound))
    }
}

// Observe consecutive samples rather than warping every time the pointer
// is near a seam. A crossing can be native or pinned to a macOS dead edge.
struct DisplayContinuity {
    private var last: (point: CGPoint, time: TimeInterval, dragging: Bool)?
    private var pending: (raw: CGPoint, until: TimeInterval, bounds: CGRect)?
    mutating func reset() { last = nil; pending = nil }
    mutating func arrived(at point: CGPoint, time: TimeInterval, dragging: Bool) {
        last = (point, time, dragging)
        pending = nil
    }

    mutating func crossing(_ point: CGPoint, delta: CGPoint, time: TimeInterval, dragging: Bool,
                           displays: [PhysicalDisplay], routes: [EdgePassage], desk: ThreeDisplayDesk? = nil) -> CGPoint? {
        let previous = last
        let queued = pending
        pending = nil
        last = (point, time, dragging)
        guard let previous, previous.dragging == dragging, time > previous.time,
              let source = displays.first(where: { $0.screen.bounds.contains(previous.point) }),
              let current = displays.first(where: { $0.screen.bounds.contains(point) }) else { return nil }
        let pinned = source.id == current.id
        let bounds = source.screen.bounds
        let side: PassageSide
        if pinned {
            guard time - previous.time < 0.25 else { return nil }
            // A sample already in flight at the crossing can still be relative
            // to the uncorrected cursor. Only translate that stream until the
            // first corrected sample, a reversal, or the original deadline.
            if let queued, time <= queued.until, queued.bounds == bounds {
                let dx = point.x - queued.raw.x, dy = point.y - queued.raw.y
                let next = CGPoint(x: previous.point.x + dx, y: previous.point.y + dy)
                // The first hardware delta after a warp can include the
                // entire warp. Its absolute position is already corrected.
                // Only rebase samples still close to the *old* trajectory.
                let rawDistance = hypot(dx, dy)
                let correctedDistance = hypot(point.x - previous.point.x, point.y - previous.point.y)
                if rawDistance <= 24, rawDistance * 2 < correctedDistance,
                   abs(dx - delta.x) <= 2, abs(dy - delta.y) <= 2, bounds.contains(next) {
                    last = (next, time, dragging)
                    pending = (point, queued.until, bounds)
                    return next
                }
            }
            if let route = routes.first(where: { $0.matches(point) }) {
                side = route.side
            } else if let desk, abs(point.y - bounds.maxY) <= 1.5, delta.y > 0,
                      desk.target(from: source, side: .bottom, mm: source.millimeters(.bottom, at: point)) != nil,
                      !routes.contains(where: { $0.side == .bottom && $0.source.id == source.id && $0.blocked.contains(point.x) }) {
                // A physical neighbor can be beyond the outer edge of the virtual desktop.
                side = .bottom
            } else { return nil }
            guard side.normal(delta) * side.sign > 0,
                  abs(side.normal(delta)) > abs(side.normal(point) - side.normal(previous.point)) else { return nil }
        } else {
            guard let direction = PassageSide.allCases.first(where: { $0.contact(bounds, current.screen.bounds) > 0 })
            else { return nil }
            let from = abs(direction.normal(previous.point) - direction.edge(bounds))
            let to = abs(direction.normal(point) - direction.edge(bounds))
            let drift = direction.along(point) - direction.along(previous.point)
            let reported = direction.normal(delta) * direction.sign
            // Trackpads can cross in fractional points with a zero integer
            // delta. After a pause accept only a short, corroborated step.
            let shortStep = from <= 8 && to <= 8 && abs(drift) <= 8 &&
                abs(from + to - reported) <= 2 && abs(drift - direction.along(delta)) <= 2
            guard from < 160, to < 160, abs(drift) < 160,
                  reported > 0 || (reported == 0 && shortStep),
                  time - previous.time < 0.25 || shortStep else { return nil }
            side = direction
        }

        let mm = source.millimeters(side, at: point)
        let candidates = displays.filter {
            $0.id != source.id && side.contact(bounds, $0.screen.bounds) > 0 &&
                side.extent($0.frame).contains(mm)
        }
        guard let target = desk?.target(from: source, side: side, mm: mm) ?? candidates.min(by: {
            abs(side.opposite.edge($0.frame) - side.edge(source.frame)) <
                abs(side.opposite.edge($1.frame) - side.edge(source.frame))
        }) else { return nil }
        let rect = target.screen.bounds
        let span = side.extent(rect)
        let along = min(span.upperBound - 1, max(span.lowerBound, target.coordinate(side, mm: mm)))
        let depth = pinned ? abs(side.normal(delta)) - abs(side.normal(point) - side.normal(previous.point))
                           : abs(side.normal(point) - side.edge(bounds))
        let inset = min((side.horizontal ? rect.height : rect.width) / 2, max(1, depth))
        let destination = side.opposite.point(rect, at: along, inset: inset)
        guard abs(destination.x - point.x) >= 1 || abs(destination.y - point.y) >= 1 else { return nil }
        arrived(at: destination, time: time, dragging: dragging)
        if !pinned, current.id == target.id, abs(side.along(destination) - side.along(point)) >= 12 {
            pending = (point, time + 0.032, rect)
        }
        return destination
    }
}
