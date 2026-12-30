import AppKit

/// A physical calibration only changes the axis parallel to the shared edge.
/// The direction and neighboring displays still come from the macOS desktop.
struct DisplayAlignment: Identifiable {
    let reference: PhysicalDisplay
    var moving: PhysicalDisplay
    let side: PassageSide
    var id: String { reference.id + "\u{1F}" + moving.id }
    var name: String { reference.screen.name + "  ↔  " + moving.screen.name }

    static func pairs(_ displays: [PhysicalDisplay]) -> [Self] {
        var results = [Self]()
        for (index, a) in displays.enumerated() {
            for b in displays.dropFirst(index + 1) {
                guard let edge = PassageSide.allCases.first(where: {
                    $0.contact(a.screen.bounds, b.screen.bounds) > 0
                }) else { continue }
                results.append(Self(reference: a, moving: b, side: edge))
            }
        }
        // Prefer the two external displays, then the longest shared edge.
        return results.sorted {
            let lhs = $0.reference.screen.builtIn || $0.moving.screen.builtIn
            let rhs = $1.reference.screen.builtIn || $1.moving.screen.builtIn
            if lhs != rhs { return !lhs }
            return $0.side.contact($0.reference.screen.bounds, $0.moving.screen.bounds) >
                $1.side.contact($1.reference.screen.bounds, $1.moving.screen.bounds)
        }
    }

    var reversed: Self { Self(reference: moving, moving: reference, side: side.opposite) }

    func translated(by distance: CGFloat) -> DisplayCalibration {
        var c = moving.calibration
        if side.horizontal { c.x += distance } else { c.y += distance }
        return c
    }

    func alignment(_ fraction: CGFloat) -> DisplayCalibration {
        func anchor(_ frame: CGRect) -> CGFloat {
            let span = side.extent(frame)
            return span.lowerBound + fraction * (span.upperBound - span.lowerBound)
        }
        return translated(by: anchor(reference.frame) - anchor(moving.frame))
    }

    // Use identical physical coordinates on both displays. Leave room at
    // the ends so neither guide gets clipped by the screen boundary.
    func guide(at fraction: CGFloat) -> CGFloat? {
        let a = side.extent(reference.frame), b = side.extent(moving.frame)
        let start = max(a.lowerBound, b.lowerBound)
        let end = min(a.upperBound, b.upperBound)
        guard end - start >= 4 else { return nil }
        return start + 2 + min(1, max(0, fraction)) * (end - start - 4)
    }

    func strips(at fraction: CGFloat) -> [CGRect] {
        guard let mm = guide(at: fraction) else { return [] }
        return [(reference, side), (moving, side.opposite)].map { display, edge in
            let bounds = display.screen.bounds
            let along = display.coordinate(edge, mm: mm)
            let length = min(320, (edge.horizontal ? bounds.height : bounds.width) * 0.35).rounded()
            let center = edge.point(bounds, at: along, inset: length / 2)
            let width: CGFloat = edge.horizontal ? 5 : length
            let height: CGFloat = edge.horizontal ? length : 5
            return CGRect(x: (center.x - width / 2).rounded(), y: (center.y - height / 2).rounded(),
                          width: width, height: height).intersection(bounds)
        }
    }
}

/// Tiny, non-interactive panels only cover the two strips at the seam.
/// No display capture and no changes to the system display arrangement.
final class AlignmentGuides: ObservableObject {
    private var panels = [NSPanel]()
    @Published private(set) var showing = false

    func show(_ frames: [CGRect], highlightLast: Bool = false) {
        guard (2...3).contains(frames.count), frames.allSatisfy({ !$0.isEmpty }) else { hide(); return }
        if panels.count != frames.count {
            panels.forEach { $0.orderOut(nil) }
            panels = frames.map { _ in
                let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
                panel.isFloatingPanel = true
                panel.level = .statusBar
                panel.hidesOnDeactivate = false
                panel.hasShadow = false
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.ignoresMouseEvents = true
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
                panel.contentView = GuideStroke()
                return panel
            }
        }
        for (frame, panel) in zip(frames, panels) {
            (panel.contentView as? GuideStroke)?.highlight = highlightLast && panel === panels.last
            panel.setFrame(frame.screenFlipped, display: true)
            panel.contentView?.needsDisplay = true
            panel.orderFrontRegardless()
        }
        if !showing { showing = true }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        if showing { showing = false }
    }

    deinit { panels.forEach { $0.orderOut(nil) } }

    private final class GuideStroke: NSView {
        var highlight = false
        override func draw(_ dirtyRect: NSRect) {
            NSColor.black.withAlphaComponent(0.85).setFill()
            bounds.fill()
            (highlight ? NSColor.systemYellow : NSColor(srgbRed: 0.18, green: 0.91, blue: 1, alpha: 1)).setFill()
            let horizontal = bounds.width > bounds.height
            bounds.insetBy(dx: horizontal ? 0 : 1, dy: horizontal ? 1 : 0).fill()
        }
    }
}
