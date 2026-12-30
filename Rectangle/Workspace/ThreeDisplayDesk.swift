import AppKit

/// A laptop below two side-by-side monitors. macOS may join its top
/// edge to only one of them even when the panel spans their physical seam.
struct ThreeDisplayDesk {
    let left: PhysicalDisplay
    let right: PhysicalDisplay
    let laptop: PhysicalDisplay

    init?(_ displays: [PhysicalDisplay]) {
        guard displays.count == 3, let book = displays.first(where: { $0.screen.builtIn }) else { return nil }
        let external = displays.filter { !$0.screen.builtIn }.sorted { $0.screen.bounds.minX < $1.screen.bounds.minX }
        guard external.count == 2,
              PassageSide.right.contact(external[0].screen.bounds, external[1].screen.bounds) > 0,
              external.contains(where: { PassageSide.top.contact(book.screen.bounds, $0.screen.bounds) > 0 })
        else { return nil }
        left = external[0]
        right = external[1]
        laptop = book
    }

    var seam: CGFloat { (left.frame.maxX + right.frame.minX) / 2 }
    var spansSeam: Bool { laptop.frame.minX < seam && laptop.frame.maxX > seam }
    var split: CGFloat { (seam - laptop.frame.minX) / laptop.frame.width }
    var laptopRange: ClosedRange<CGFloat> { 0.01 ... 0.99 }
    var guideHeight: CGFloat { right.frame.midY }
    var leftFraction: CGFloat { (guideHeight - left.frame.minY) / left.frame.height }
    var heightRange: ClosedRange<CGFloat> {
        let radius = min(left.frame.height, right.frame.height) * 0.48 / left.frame.height
        return 0.5 - radius ... 0.5 + radius
    }

    func calibration(forLaptop: Bool, fraction: CGFloat) -> DisplayCalibration {
        var c = forLaptop ? laptop.calibration : left.calibration
        // The slider moves the actual line. Its display origin moves in
        // the opposite direction, keeping the reference fixed in space.
        if forLaptop { c.x += (split - fraction) * laptop.frame.width }
        else { c.y += (leftFraction - fraction) * left.frame.height }
        return c
    }

    func target(from source: PhysicalDisplay, side: PassageSide, mm: CGFloat) -> PhysicalDisplay? {
        guard spansSeam else { return nil }
        if source.id == laptop.id, side == .top {
            return mm < seam ? left : right
        }
        guard side == .bottom, laptop.frame.minX <= mm, mm < laptop.frame.maxX,
              source.id == left.id || source.id == right.id else { return nil }
        return laptop
    }

    func lines(forLaptop: Bool) -> [CGRect] {
        if forLaptop {
            guard spansSeam else { return [] }
            let l = left.screen.bounds, r = right.screen.bounds, b = laptop.screen.bounds
            let x = min(b.maxX - 5, max(b.minX, (b.minX + split * b.width - 2.5).rounded()))
            return [
                CGRect(x: l.maxX - 3, y: l.maxY - 156, width: 3, height: 156),
                CGRect(x: r.minX, y: r.maxY - 156, width: 3, height: 156),
                CGRect(x: x, y: b.minY, width: 5, height: min(240, b.height * 0.4))
            ]
        }
        guard leftFraction > 0 && leftFraction < 1 else { return [] }
        return [right, left].map { display in
            let b = display.screen.bounds
            let length = min(320, b.width * 0.4)
            let y = display.coordinate(.left, mm: guideHeight)
            return CGRect(x: display.id == left.id ? b.maxX - length : b.minX,
                          y: min(b.maxY - 5, max(b.minY, (y - 2.5).rounded())), width: length, height: 5)
        }
    }
}
