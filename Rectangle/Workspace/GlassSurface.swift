import AppKit

/// A single outer silhouette, with the live windows cut out of the material.
/// The first two frames meet along the requested axis. All frames are top-down.
struct GlassSurface {
    let outline: CGPath
    let material: CGPath

    static func round(_ rect: CGRect, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    init(frames: [CGRect], vertical: Bool? = nil) {
        let rim: CGFloat = 6.5
        func shell(_ r: CGRect) -> CGPath {
            Self.round(r.insetBy(dx: -rim, dy: -rim), radius: 18)
        }
        var hull: CGPath
        if let vertical, frames.count >= 2 {
            let moving = frames[0], target = frames[1]
            let base = frames.dropFirst().reduce(CGRect.null) { $0.union($1) }
            let a = GlassJoin.axis(moving, vertical), b = GlassJoin.axis(target, vertical)
            let left = a.midX < b.midX ? a : b, right = a.midX < b.midX ? b : a
            let gap = right.minX - left.maxX
            if gap <= 14 && abs(a.minY - b.minY) < 3 && abs(a.maxY - b.maxY) < 3 {
                hull = shell(base.union(moving))
            } else {
                // The long side of a T grows as the short side shrinks.
                // Do not fill the still-empty quadrant below the short side.
                let aligned = frames.count == 2 || frames.dropFirst().allSatisfy {
                    let r = GlassJoin.axis($0, vertical)
                    return abs(r.minX - b.minX) <= 2 && abs(r.maxX - b.maxX) <= 2
                }
                let fixed = aligned ? shell(base) : frames.dropFirst(2).reduce(shell(target)) {
                    $0.union(shell($1))
                }
                hull = fixed.union(shell(moving))
                if gap > 2 {
                    let bridge = Self.bridge(left: left, right: right, rim: rim)
                    var swap = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
                    hull = hull.union(vertical ? bridge.copy(using: &swap)! : bridge)
                }
            }
        } else {
            hull = shell(frames.reduce(CGRect.null) { $0.union($1) })
        }
        outline = hull
        material = frames.reduce(hull) {
            $0.subtracting(Self.round($1.insetBy(dx: -0.25, dy: -0.25), radius: 12))
        }
    }

    private static func bridge(left: CGRect, right: CGRect, rim: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let lo = max(left.minY, right.minY), hi = min(left.maxY, right.maxY)
        let mid = (lo + hi) / 2, half = (hi - lo) / 2
        let gap = right.minX - left.maxX
        let x = left.maxX + rim - 1, end = right.minX - rim + 1
        let center = (x + end) / 2
        guard end > x, half > 20 else { return path }
        let radius = min(half * 0.37, (end - x) / 2)
        let neck = min(half - radius - 6, half * 0.48)
        let top = mid - neck, bottom = mid + neck
        if gap <= GlassJoin.contact {
            // Quarter arcs become tangent at the throat as the windows meet.
            let h = radius * 0.56
            path.move(to: CGPoint(x: x, y: top - radius))
            path.addCurve(to: CGPoint(x: center, y: top), control1: CGPoint(x: x, y: top - radius + h),
                          control2: CGPoint(x: center - h, y: top))
            path.addCurve(to: CGPoint(x: end, y: top - radius), control1: CGPoint(x: center + h, y: top),
                          control2: CGPoint(x: end, y: top - radius + h))
            path.addLine(to: CGPoint(x: end, y: bottom + radius))
            path.addCurve(to: CGPoint(x: center, y: bottom), control1: CGPoint(x: end, y: bottom + radius - h),
                          control2: CGPoint(x: center + h, y: bottom))
            path.addCurve(to: CGPoint(x: x, y: bottom + radius), control1: CGPoint(x: center - h, y: bottom),
                          control2: CGPoint(x: x, y: bottom + radius - h))
            path.closeSubpath()
        } else {
            let t = max(0, (GlassJoin.reach - gap) / (GlassJoin.reach - GlassJoin.contact))
            let reach = (GlassJoin.contact / 2 - rim + 1) * t * t * (3 - 2 * t)
            for (root, tip) in [(x, x + reach), (end, end - reach)] {
                path.move(to: CGPoint(x: root, y: top - radius))
                path.addCurve(to: CGPoint(x: tip, y: top + 9), control1: CGPoint(x: root, y: top),
                              control2: CGPoint(x: tip, y: top - 10))
                path.addLine(to: CGPoint(x: tip, y: bottom - 9))
                path.addCurve(to: CGPoint(x: root, y: bottom + radius), control1: CGPoint(x: tip, y: bottom + 10),
                              control2: CGPoint(x: root, y: bottom))
                path.closeSubpath()
            }
        }
        return path
    }
}

final class GlassOverlay {
    static let translucency = "windows.glassTranslucency"
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private let view = NSView()
    private let blur = NSVisualEffectView()
    private let mask = CAShapeLayer()
    private let rim = CAShapeLayer()
    private let tint = CAGradientLayer()
    private let grip = CAShapeLayer()
    private let outside = CAShapeLayer()
    private let shine = CAGradientLayer()
    private let edge = CAShapeLayer()
    private var fade: Timer?
    private var gripArea: CGRect?
    private var stripBounds: CGRect?

    init() {
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.animationBehavior = .none
        panel.contentView = view
        view.wantsLayer = true
        blur.material = .underWindowBackground
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.mask = mask
        blur.alphaValue = 0.23
        view.addSubview(blur)
        tint.startPoint = CGPoint(x: 0.08, y: 1)
        tint.endPoint = CGPoint(x: 0.78, y: 0)
        shine.startPoint = CGPoint(x: 0.25, y: 1)
        shine.endPoint = CGPoint(x: 0.62, y: 0)
        shine.colors = [0.94, 0.18, 0.03, 0.54].map { NSColor.white.withAlphaComponent($0).cgColor }
        edge.fillColor = nil
        edge.lineWidth = 2.8
        edge.strokeColor = NSColor.white.cgColor
        shine.mask = edge
        tint.mask = CAShapeLayer()
        rim.fillColor = nil
        rim.strokeColor = NSColor.white.withAlphaComponent(0.72).cgColor
        rim.lineWidth = 1.2
        rim.shadowColor = NSColor.black.cgColor
        rim.mask = outside
        rim.shadowOpacity = 0.34
        rim.shadowRadius = 9
        rim.shadowOffset = CGSize(width: 0, height: -4)
        grip.fillColor = NSColor.white.cgColor
        grip.shadowOpacity = 0.4
        grip.shadowRadius = 2
        grip.shadowOffset = .zero
        for layer in [tint, rim, shine, grip] { view.layer?.addSublayer(layer) }
    }

    func show(_ frames: [CGRect], vertical: Bool? = nil, handle: CGPoint? = nil) {
        guard frames.count >= 2 else { hide(); return }
        fade?.invalidate()
        fade = nil
        panel.alphaValue = 1
        if frames.count == 3, let handle {
            showDivider(frames, handle: handle)
            return
        }
        stripBounds = nil
        let area = frames.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -30, dy: -30).integral
        let local = frames.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if panel.frame != area.screenFlipped { panel.setFrame(area.screenFlipped, display: false) }
        blur.frame = view.bounds
        let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency &&
            !UserDefaults.standard.bool(forKey: Self.translucency)
        blur.isHidden = solid
        for layer in [tint, rim, shine, grip, edge, outside, mask] { layer.frame = view.bounds }
        tint.mask?.frame = view.bounds
        tint.colors = solid
            ? [0.99, 0.85, 0.68, 0.9].map { NSColor(white: $0, alpha: 1).cgColor }
            : [0.50, 0.23, 0.11, 0.32].map { NSColor.white.withAlphaComponent($0).cgColor }
        // While dragging a divider the windows are disjoint, so holes
        // need no boolean path operations. Overlapping previews still use
        // the full glass silhouette.
        let tiled = handle != nil && local.indices.allSatisfy { i in
            local.prefix(i).allSatisfy { !$0.intersects(local[i]) }
        }
        let holes = local.map { Self.windowPath($0, height: area.height) }
        let tintMask = tint.mask as? CAShapeLayer
        let rule: CAShapeLayerFillRule = tiled ? .evenOdd : .nonZero
        mask.fillRule = rule
        tintMask?.fillRule = rule
        outside.fillRule = rule
        if tiled {
            let bounds = view.bounds.insetBy(dx: 30 - 6.5, dy: 30 - 6.5)
            let outline = GlassSurface.round(bounds, radius: 18)
            let cutout = CGMutablePath(), shadow = CGMutablePath()
            cutout.addPath(outline)
            shadow.addRect(view.bounds)
            for hole in holes {
                cutout.addPath(hole)
                shadow.addPath(hole)
            }
            mask.path = cutout
            rim.path = outline
            outside.path = shadow
        } else {
            let shape = GlassSurface(frames: local, vertical: vertical)
            var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: area.height)
            mask.path = shape.material.copy(using: &flip)
            rim.path = shape.outline.copy(using: &flip)
            outside.path = holes.reduce(CGPath(rect: view.bounds, transform: nil)) { $0.subtracting($1) }
        }
        tintMask?.path = mask.path
        edge.path = rim.path
        rim.shadowPath = rim.path
        gripArea = handle == nil ? nil : area
        if let handle {
            let a = frames[0], b = frames[1]
            let horizontal = min(abs(a.maxY - b.minY), abs(b.maxY - a.minY))
                < min(abs(a.maxX - b.minX), abs(a.minX - b.maxX))
            moveGrip(to: handle, stacked: horizontal)
        } else {
            grip.path = nil
        }
        CATransaction.commit()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    // A T can span a whole ultrawide display. Composite one narrow band
    // while resizing instead of rebuilding a screen-sized blur and shadow.
    private func showDivider(_ frames: [CGRect], handle: CGPoint) {
        let a = frames[0], b = frames[1]
        let stacked = abs(a.maxY - b.minY) < abs(a.maxX - b.minX)
        let bounds = frames.reduce(CGRect.null) { $0.union($1) }
        let strip = stacked ? CGRect(x: bounds.minX, y: handle.y - 6, width: bounds.width, height: 12)
                            : CGRect(x: handle.x - 6, y: bounds.minY, width: 12, height: bounds.height)
        if stripBounds != bounds || gripArea?.size != strip.size || !panel.isVisible {
            stripBounds = bounds
            gripArea = strip
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            panel.setFrame(strip.screenFlipped, display: false)
            blur.frame = view.bounds
            let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency &&
                !UserDefaults.standard.bool(forKey: Self.translucency)
            blur.isHidden = solid
            for layer in [mask, tint, rim, shine, edge, grip, outside] { layer.frame = view.bounds }
            tint.mask?.frame = view.bounds
            let path = GlassSurface.round(view.bounds.insetBy(dx: 1, dy: 1), radius: 5)
            mask.path = path
            (tint.mask as? CAShapeLayer)?.path = path
            tint.colors = (solid ? [0.95, 0.8, 0.95] : [0.42, 0.14, 0.42]).map {
                NSColor.white.withAlphaComponent(CGFloat($0)).cgColor
            }
            outside.path = CGPath(rect: view.bounds, transform: nil)
            rim.path = path
            rim.shadowPath = path
            edge.path = path
            CATransaction.commit()
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        moveGrip(to: handle, stacked: stacked)
    }

    // The small grip follows input independently of slow AX clients.
    // Only redraw the glass mask when the real window frames change.
    func moveGrip(to point: CGPoint, stacked: Bool) {
        guard var area = gripArea else { return }
        if let bounds = stripBounds {
            if stacked {
                area.origin.y = min(bounds.maxY - 12, max(bounds.minY, point.y - 6))
            } else {
                area.origin.x = min(bounds.maxX - 12, max(bounds.minX, point.x - 6))
            }
            if area != gripArea {
                panel.setFrameOrigin(area.screenFlipped.origin)
                gripArea = area
            }
        }
        let x = point.x - area.minX, y = area.maxY - point.y
        let rect = stacked ? CGRect(x: x - 20, y: y - 2, width: 40, height: 4)
                           : CGRect(x: x - 2, y: y - 20, width: 4, height: 40)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        grip.path = GlassSurface.round(rect, radius: 2)
        CATransaction.commit()
    }

    private static func windowPath(_ r: CGRect, height: CGFloat) -> CGPath {
        GlassSurface.round(r.screenFlipped(primaryScreenMaxY: height), radius: 12)
    }

    func hide(after delay: TimeInterval = 0) {
        fade?.invalidate()
        fade = nil
        guard panel.isVisible else { return }
        if delay == 0 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        // Returning to an edge must also cancel an already-running fade.
        // A queued NSWindow alpha animation can otherwise hide a new join.
        let start = CACurrentMediaTime() + delay
        let timer = Timer(fire: Date(timeIntervalSinceNow: delay), interval: 1.0 / 60, repeats: true) {
            [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let t = min(1, max(0, (CACurrentMediaTime() - start) / 0.18))
            self.panel.alphaValue = 1 - t * t * (3 - 2 * t)
            if t >= 1 {
                timer.invalidate()
                self.fade = nil
                self.panel.orderOut(nil)
            }
        }
        fade = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
