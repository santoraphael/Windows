import AppKit

/// AX coordinates throughout. Rotating a vertical join into a horizontal one
/// keeps the screen clamp, split and minimum-size rules identical on both axes.
struct GlassJoin {
    static let preference = "windows.glassJoin"
    static let gap: CGFloat = 12
    static let reach: CGFloat = 112
    static let contact: CGFloat = 68
    let moving: WindowInfo
    let anchor: WindowInfo
    let sibling: WindowInfo?
    let vertical: Bool
    let before: Bool
    let distance: CGFloat
    let screen: CGRect
    private(set) var fillsColumn = false
    var members: [WindowInfo] { [moving, anchor] + [sibling].compactMap { $0 } }
    var connected: Bool { distance <= Self.contact }

    var usesFittedPreview: Bool {
        connected && (fillsColumn || members.contains { !screen.insetBy(dx: -2, dy: -2).contains($0.frame) })
    }

    // A drop into a column can go directly from no preview to a 12 pt
    // seam. Animate the two facing glass edges, never the AX rectangles.
    static let approachDuration: TimeInterval = 0.30

    func approachFrames(_ frames: [CGRect], elapsed: TimeInterval) -> [CGRect] {
        guard frames.count >= 2, elapsed < Self.approachDuration else { return frames }
        let near = before ? 0 : 1, far = 1 - near
        var a = Self.axis(frames[near], vertical), b = Self.axis(frames[far], vertical)
        let t = max(0, elapsed / Self.approachDuration)
        let opening = (Self.reach - Self.gap) * (1 - t * t * (3 - 2 * t))
        let inset = min((Self.gap + opening - (b.minX - a.maxX)) / 2,
                        a.width - 32, b.width - 32)
        guard inset > 0 else { return frames }
        a.size.width -= inset
        b.origin.x += inset
        b.size.width -= inset
        var result = frames
        result[near] = Self.axis(a, vertical)
        result[far] = Self.axis(b, vertical)
        return result
    }

    static func axis(_ r: CGRect, _ vertical: Bool) -> CGRect {
        vertical ? CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width) : r
    }

    static func nearest(moving: WindowInfo, windows: [WindowInfo], screen: CGRect,
                        pointer: CGPoint? = nil) -> GlassJoin? {
        let m = moving.frame
        guard moving.isOnScreen, moving.level == 0, moving.alpha > 0,
              m.width >= 120, m.height >= 80, m.intersects(screen) else { return nil }
        let others = windows.filter { $0.id != moving.id && $0.level == 0 && $0.isOnScreen && $0.alpha > 0 }
        let eligible = others.filter {
            let part = screen.intersection($0.frame)
            return $0.frame.width >= 120 && $0.frame.height >= 80 &&
                part.width >= min(100, $0.frame.width / 2) && part.height >= min(64, $0.frame.height / 2)
        }
        func visible(_ window: WindowInfo, at point: CGPoint) -> Bool {
            others.first(where: { $0.frame.contains(point) })?.id == window.id
        }
        // A full-height pair has no reachable edge below either window.
        // Use the title-bar pointer to pick a column even for a wide incoming
        // window. Also recognize the vacant slot left by dragging out of a T.
        if let pointer, screen.contains(pointer), m.insetBy(dx: -32, dy: -32).contains(pointer) {
            for anchor in eligible {
                let a = anchor.frame
                guard pointer.x >= a.minX, pointer.x < a.maxX,
                      screen.insetBy(dx: -2, dy: -2).contains(a),
                      visible(anchor, at: a.centerPoint) else { continue }
                let above = a.minY - screen.minY, below = screen.maxY - a.maxY
                let full = above <= 14 && below <= 14
                let before: Bool
                if full {
                    guard pointer.y <= a.minY + a.height * 0.30 || pointer.y >= a.midY - 24 else { continue }
                    before = pointer.y < a.midY - 24
                } else if above <= 14 && below >= 92 &&
                            pointer.y >= min(a.maxY - contact, screen.midY - 24) {
                    before = false
                } else if below <= 14 && above >= 92 &&
                            pointer.y <= max(a.minY + contact, screen.minY + screen.height * 0.30) {
                    before = true
                } else { continue }
                guard let sibling = eligible.first(where: {
                    let c = $0.frame
                    let seam = max(c.minX - a.maxX, a.minX - c.maxX)
                    return $0.id != anchor.id && (-2...14).contains(seam)
                        && abs(c.minY - screen.minY) <= 14 && abs(c.maxY - screen.maxY) <= 14
                        && screen.insetBy(dx: -2, dy: -2).contains(c) && visible($0, at: c.centerPoint)
                }) else { continue }
                // A foreground window over the drop slot owns the pointer.
                // Ignore a background app exposed behind the missing tile.
                if others.prefix(while: { $0.id != anchor.id }).contains(where: {
                    $0.frame.contains(pointer)
                }) { return nil }
                var plan = GlassJoin(moving: moving, anchor: anchor, sibling: sibling, vertical: true,
                                     before: before, distance: 0, screen: screen)
                plan.fillsColumn = true
                if plan.destinations() != nil { return plan }
            }
        }
        var best: GlassJoin?
        var score = CGFloat.infinity
        for anchor in eligible {
            for vertical in [false, true] {
                let a = axis(anchor.frame, vertical), b = axis(m, vertical)
                let area = axis(screen, vertical)
                let visibleA = a.intersection(area), visibleB = b.intersection(area)
                var before = b.midX < a.midX
                var distance = before ? a.minX - b.maxX : b.minX - a.maxX
                // A window covering the whole axis has no reachable outside
                // edge. Let the pointer choose the side within its visible rim.
                if distance < -18, a.width >= area.width || b.width >= area.width,
                   let pointer, screen.contains(pointer) {
                    let x = vertical ? pointer.y : pointer.x
                    before = x < visibleA.midX
                    let proximity = abs(x - (before ? visibleA.minX : visibleA.maxX))
                    guard proximity < min(contact, visibleA.width / 4) else { continue }
                    distance = proximity
                }
                guard (-18...reach).contains(distance) else { continue }
                let lo = max(visibleA.minY, visibleB.minY), hi = min(visibleA.maxY, visibleB.maxY)
                guard hi - lo >= 40 else { continue }
                let overlap = (hi - lo) / min(visibleA.height, visibleB.height)
                let cost = abs(distance) + 64 * (1 - overlap)
                let x = before ? visibleA.minX + 8 : visibleA.maxX - 8, y = (lo + hi) / 2
                guard overlap >= 0.55, cost < score,
                      visible(anchor, at: vertical ? CGPoint(x: y, y: x) : CGPoint(x: x, y: y))
                else { continue }
                // When stacking on one half of an existing pair the other half
                // must grow with it. Only adopt an aligned, exposed neighbor.
                let sibling = eligible.first {
                    let c = axis($0.frame, vertical)
                    let seam = max(c.minY - a.maxY, a.minY - c.maxY)
                    return $0.id != anchor.id && abs(c.minX - a.minX) <= 2 && abs(c.maxX - a.maxX) <= 2
                        && (-2...gap).contains(seam) && visible($0, at: screen.intersection($0.frame).centerPoint)
                }
                let plan = GlassJoin(moving: moving, anchor: anchor, sibling: sibling, vertical: vertical,
                                     before: before, distance: distance, screen: screen)
                guard plan.destinations() != nil else { continue }
                best = plan
                score = cost
            }
        }
        return best
    }

    func destinations(minimums: [CGWindowID: CGSize] = [:], acceptedSize: CGSize? = nil) -> [CGRect]? {
        let a = Self.axis(anchor.frame, vertical), b = Self.axis(moving.frame, vertical)
        let area = Self.axis(screen, vertical)
        func minimum(_ w: WindowInfo) -> CGSize {
            let size = minimums[w.id] ?? .zero
            let rect = CGRect(x: 0, y: 0, width: max(120, size.width), height: max(80, size.height))
            return Self.axis(rect, vertical).size
        }
        let minA = minimum(anchor), minB = minimum(moving)
        let minOther = sibling.map(minimum) ?? .zero
        let span = fillsColumn ? area.width : min(area.width, max(a.width + Self.gap + b.width,
                                       minA.width + Self.gap + minB.width, minOther.width))
        let available = span - Self.gap
        guard available >= minA.width + minB.width, span >= minOther.width else { return nil }
        let start = min(max(area.minX, before ? a.maxX - span : a.minX), area.maxX - span)
        let balance = sibling != nil || a.width >= area.width || b.width >= area.width
        let keepSplit = fillsColumn && a.width < area.width - 28
        let accepted = acceptedSize.map { Self.axis(CGRect(origin: .zero, size: $0), vertical).size }
        let desired = accepted.map { available - $0.width } ?? (balance && !keepSplit ? (available / 2).rounded() : a.width)
        let width = max(minA.width, min(desired, available - minB.width))
        let crossMin = max(minA.height, minB.height)
        var top: CGFloat, height: CGFloat
        var companion: CGRect?
        if let sibling {
            // Fit the perpendicular pair as a unit. Preserve its original
            // divider where possible and keep the outside edges aligned.
            let c = Self.axis(sibling.frame, vertical)
            let total = min(area.height, max(a.height + c.height + Self.gap,
                                             crossMin + minOther.height + Self.gap))
            guard total >= crossMin + minOther.height + Self.gap else { return nil }
            let y = min(max(area.minY, min(a.minY, c.minY)), area.maxY - total)
            let room = total - Self.gap
            let ideal = total < a.height + c.height ? (room * a.height / (a.height + c.height)).rounded() : a.height
            height = min(max(accepted?.height ?? ideal, crossMin), room - minOther.height)
            let otherHeight = room - height
            top = c.minY < a.minY ? y + otherHeight + Self.gap : y
            let otherTop = c.minY < a.minY ? y : y + height + Self.gap
            companion = CGRect(x: start, y: otherTop, width: span, height: otherHeight)
        } else {
            guard crossMin <= area.height else { return nil }
            height = min(area.height, max(accepted?.height ?? a.height, crossMin))
            top = min(max(area.minY, a.minY), area.maxY - height)
        }
        let left = CGRect(x: start, y: top, width: before ? available - width : width, height: height)
        let right = CGRect(x: left.maxX + Self.gap, y: top, width: available - left.width, height: height)
        var targets = before ? [left, right] : [right, left]
        if let companion { targets.append(companion) }
        let frames = targets.map { Self.axis($0, vertical) }
        for (member, frame) in zip(members, frames) {
            let minSize = minimums[member.id] ?? .zero
            guard frame.width >= max(120, minSize.width), frame.height >= max(80, minSize.height),
                  screen.contains(frame) else { return nil }
        }
        return frames
    }

    // Terminal can ignore a whole AX resize when the frame extends past
    // the display edge. Leave room for row and column rounding on retry.
    func retryInsideDisplay(_ target: CGRect, actual: CGRect) -> CGRect? {
        guard actual.isValidWindowFrame, screen.contains(target), !screen.contains(actual),
              actual.width > target.width + 3 || actual.height > target.height + 3 else { return nil }
        var inset = target
        inset.origin.x = max(screen.minX, min(target.minX, screen.maxX - target.width - 48))
        inset.origin.y = max(screen.minY, min(target.minY, screen.maxY - target.height - 48))
        return inset != actual ? inset : nil
    }

    // Some clients expose no AX minimum and accept a larger size than
    // requested. Learn only the refused axes, and only for this join.
    func fitRefusedSizes(_ targets: [CGRect], actual: [CGRect],
                         minimums: inout [CGWindowID: CGSize]) -> [CGRect]? {
        guard targets.count == members.count, actual.count == targets.count,
              actual.allSatisfy(\.isValidWindowFrame) else { return nil }
        var changed = false
        for i in targets.indices {
            let id = members[i].id
            var size = minimums[id] ?? .zero
            if actual[i].width > targets[i].width + 3 && actual[i].width > size.width {
                size.width = actual[i].width
            }
            if actual[i].height > targets[i].height + 3 && actual[i].height > size.height {
                size.height = actual[i].height
            }
            if size != (minimums[id] ?? .zero) {
                minimums[id] = size
                changed = true
            }
        }
        return changed ? destinations(minimums: minimums) : nil
    }

    // Terminal-like clients accept whole character cells. Keep the outer
    // edges fixed and give the few surplus points to the adjacent windows.
    func refit(_ targets: [CGRect], actual: [CGRect], minimums: [CGWindowID: CGSize]) -> [CGRect]? {
        guard targets.count == members.count, actual.count == targets.count,
              actual[0].isValidWindowFrame, actual[0].size != targets[0].size,
              abs(actual[0].width - targets[0].width) <= 24,
              abs(actual[0].height - targets[0].height) <= 24,
              let fitted = destinations(minimums: minimums, acceptedSize: actual[0].size),
              fitted[0].size == actual[0].size, GlassGroup.intact(fitted) else { return nil }
        return fitted
    }

    static func progress(_ t: TimeInterval) -> CGFloat {
        guard t < 0.50 else { return 1 }
        let damping = 0.75, speed = 13.9, k = sqrt(1 - damping * damping)
        let angle = speed * k * max(0, t)
        return 1 - exp(-speed * damping * max(0, t)) * (cos(angle) + damping / k * sin(angle))
    }

    static func interpolate(_ start: CGRect, _ end: CGRect, _ p: CGFloat, screen: CGRect? = nil) -> CGRect {
        func lerp(_ x: CGFloat, _ y: CGFloat) -> CGFloat { (x + (y - x) * p).rounded() }
        let sample = CGRect(x: lerp(start.minX, end.minX), y: lerp(start.minY, end.minY),
                            width: lerp(start.width, end.width), height: lerp(start.height, end.height))
        // A spring can overshoot the usable display. Settle directly at
        // the target on that axis, keeping the bounce on the other axis.
        guard let screen else { return sample }
        var frame = sample
        if sample.width <= 0 || (p >= 1 && (sample.minX < screen.minX || sample.maxX > screen.maxX)) {
            frame.origin.x = end.minX
            frame.size.width = end.width
        }
        if sample.height <= 0 || (p >= 1 && (sample.minY < screen.minY || sample.maxY > screen.maxY)) {
            frame.origin.y = end.minY
            frame.size.height = end.height
        }
        return frame
    }
}
