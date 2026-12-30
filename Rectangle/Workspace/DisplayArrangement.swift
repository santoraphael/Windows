import AppKit

/// Native desktop positions are logical points. Always anchor the current
/// primary display at (0, 0), even if the user drags that display.
struct DisplayArrangement: Equatable {
    let primary: String
    var frames: [String: CGRect]

    init?(_ topology: Topology) {
        guard topology.safe, topology.screens.count > 1,
              let main = topology.screens.first(where: { $0.bounds.origin == .zero }) else { return nil }
        primary = main.id
        frames = Dictionary(uniqueKeysWithValues: topology.screens.map { ($0.id, $0.bounds) })
    }

    private func neighbors(of id: String) -> Set<String> {
        var reached: Set<String> = [id]
        var stack = [id]
        while let key = stack.popLast(), let frame = frames[key] {
            for (other, rect) in frames where !reached.contains(other) {
                if PassageSide.allCases.contains(where: { $0.contact(frame, rect) > 0 }) {
                    reached.insert(other)
                    stack.append(other)
                }
            }
        }
        return reached
    }

    var valid: Bool {
        guard frames[primary]?.origin == .zero, neighbors(of: primary).count == frames.count else { return false }
        return frames.allSatisfy { id, r in
            !r.isEmpty && r.origin.x.isFinite && r.origin.y.isFinite &&
                !frames.contains { $0.key != id && !$0.value.intersection(r).isEmpty }
        }
    }

    private func anchored() -> Self {
        guard let main = frames[primary] else { return self }
        var result = self
        result.frames = frames.mapValues { $0.offsetBy(dx: -main.minX, dy: -main.minY) }
        return result
    }

    // Enumerate contact positions along all four edges. Include obstacle
    // corners so that a drop near an inside corner cannot overlap a third screen.
    private func closest(_ r: CGRect, against others: [CGRect]) -> CGRect? {
        var best: (CGRect, CGFloat)?
        func consider(_ x: CGFloat, _ y: CGFloat) {
            let candidate = CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: r.size)
            let cost = hypot(candidate.minX - r.minX, candidate.minY - r.minY)
            guard cost < (best?.1 ?? .infinity),
                  !others.contains(where: { !$0.intersection(candidate).isEmpty }),
                  others.contains(where: { b in PassageSide.allCases.contains { $0.contact(candidate, b) > 0 } })
            else { return }
            best = (candidate, cost)
        }
        let xs = [r.minX] + others.flatMap { [$0.minX, $0.maxX, $0.minX - r.width, $0.maxX - r.width] }
        let ys = [r.minY] + others.flatMap { [$0.minY, $0.maxY, $0.minY - r.height, $0.maxY - r.height] }
        for b in others {
            for x in xs { consider(x, b.minY - r.height); consider(x, b.maxY) }
            for y in ys { consider(b.minX - r.width, y); consider(b.maxX, y) }
        }
        return best?.0
    }

    func dropping(_ id: String, translation: CGSize) -> Self? {
        guard let rect = frames[id] else { return nil }
        let requested = rect.offsetBy(dx: translation.width, dy: translation.height)
        let others = frames.keys.sorted().filter { $0 != id }.compactMap { frames[$0] }
        guard let moved = closest(requested, against: others) else { return nil }
        var result = self
        result.frames[id] = moved
        // Moving the only bridge can leave an island. Reattach it without
        // changing the relative positions of the screens on that island.
        var connected = result.neighbors(of: id)
        while connected.count < frames.count {
            let placed = connected.sorted().compactMap { result.frames[$0] }
            let rest = Set(frames.keys).subtracting(connected)
            var best: (Self, CGFloat)?
            for key in rest.sorted() {
                guard let old = result.frames[key], let near = closest(old, against: placed) else { continue }
                let dx = near.minX - old.minX, dy = near.minY - old.minY
                guard hypot(dx, dy) < (best?.1 ?? .infinity) else { continue }
                var trial = result
                let island = result.neighbors(of: key)
                for other in island { trial.frames[other] = result.frames[other]?.offsetBy(dx: dx, dy: dy) }
                guard island.allSatisfy({ a in
                    guard let r = trial.frames[a] else { return false }
                    return !trial.frames.contains { !island.contains($0.key) && !$0.value.intersection(r).isEmpty }
                }) else { continue }
                best = (trial, hypot(dx, dy))
            }
            guard let next = best?.0 else { return nil }
            result = next
            let joined = result.neighbors(of: id)
            guard joined.count > connected.count else { return nil }
            connected = joined
        }
        let final = result.anchored()
        return final.valid ? final : nil
    }

    func matching(_ desk: ThreeDisplayDesk) -> Self? {
        guard desk.spansSeam, var a = frames[desk.left.id], var b = frames[desk.right.id],
              var book = frames[desk.laptop.id] else { return nil }
        let seam = (book.width * desk.split).rounded()
        a.origin = CGPoint(x: seam - a.width, y: -a.height)
        b.origin = CGPoint(x: seam, y: -b.height)
        book.origin = .zero
        var result = self
        result.frames = [desk.left.id: a, desk.right.id: b, desk.laptop.id: book]
        let final = result.anchored()
        return final.valid ? final : nil
    }
}

struct DisplayTransaction {
    let original: DisplayArrangement
    let proposed: DisplayArrangement
    let ids: [String: CGDirectDisplayID]

    init?(original: DisplayArrangement, proposed: DisplayArrangement) {
        guard original.valid, proposed.valid, original.primary == proposed.primary,
              original.frames.mapValues(\.size) == proposed.frames.mapValues(\.size),
              DisplayArrangement(ScreenTopologyService.current()) == original else { return nil }
        var ids = [String: CGDirectDisplayID]()
        for screen in NSScreen.screens {
            guard let n = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber,
                  let key = original.frames.first(where: { $0.value == CGDisplayBounds(n.uint32Value) })?.key
            else { return nil }
            ids[key] = n.uint32Value
        }
        self.original = original
        self.proposed = proposed
        self.ids = ids
        guard ids.count == original.frames.count, matches(original) else { return nil }
    }

    func matches(_ layout: DisplayArrangement) -> Bool {
        ids[original.primary] == CGMainDisplayID() && ids.allSatisfy { key, id in
            CGDisplayIsActive(id) != 0 && CGDisplayIsInMirrorSet(id) == 0 && CGDisplayBounds(id) == layout.frames[key]
        }
    }

    func apply(_ layout: DisplayArrangement, permanent: Bool) -> Bool {
        guard layout.valid, ids[original.primary] == CGMainDisplayID(),
              ids.count == NSScreen.screens.count, ids.allSatisfy({ key, id in
                  CGDisplayIsActive(id) != 0 && CGDisplayIsInMirrorSet(id) == 0 &&
                      CGDisplayBounds(id).size == layout.frames[key]?.size
              }) else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        for key in ids.keys.sorted() where key != original.primary {
            guard let id = ids[key], let r = layout.frames[key],
                  let x = Int32(exactly: r.minX), let y = Int32(exactly: r.minY),
                  CGConfigureDisplayOrigin(config, id, x, y) == .success else {
                CGCancelDisplayConfiguration(config)
                return false
            }
        }
        return CGCompleteDisplayConfiguration(config, permanent ? .permanently : .forAppOnly) == .success
    }
}
