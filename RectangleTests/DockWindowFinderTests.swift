import AppKit
import XCTest
@testable import Rectangle

final class DockWindowFinderTests: XCTestCase {
    private let windows: [DockWindow] = [
        .init(id: 1, title: "Relatório de março", minimized: false, preview: nil),
        .init(id: 4, title: "Notas de reunião", minimized: true, preview: nil),
        .init(id: 6, title: "Relatório de março", minimized: true, preview: nil),
        .init(id: 8, title: "Notas de abril", minimized: false, preview: nil)
    ]

    func testMinimizedWindowChangingAccessibilitySubroleIsStillSearchable() {
        XCTAssertTrue(DockWindowFinder.includes(subrole: "AXDialog", minimized: true))
        XCTAssertTrue(DockWindowFinder.includes(subrole: nil, minimized: true))
        XCTAssertTrue(DockWindowFinder.includes(subrole: "AXStandardWindow", minimized: false))
        XCTAssertFalse(DockWindowFinder.includes(subrole: "AXFloatingWindow", minimized: false))
    }

    func testMatchingIncludesMinimizedAndDuplicateTitles() {
        XCTAssertEqual(DockWindow.matching(windows, query: "MARCO rela").map(\.id), [1, 6])
        XCTAssertEqual(DockWindow.matching(windows, query: "  reuniao  ").map(\.id), [4])
        XCTAssertEqual(DockWindow.matching(windows, query: "   ").map(\.id), [1, 4, 6, 8])
        XCTAssertTrue(DockWindow.matching(windows, query: "inexistente").isEmpty)
    }

    func testSearchResetsSelectionAndEmptyResultsCannotOpenAnotherWindow() {
        let m = DockGalleryModel(name: "Example", icon: NSImage(), windows: windows, columns: 2)
        m.move(m.columns)
        XCTAssertEqual(m.current?.id, 6)
        m.query = "notas"
        XCTAssertEqual(m.current?.id, 4)
        m.move(10)
        XCTAssertEqual(m.current?.id, 8)
        m.query = "zero"
        m.move(-1)
        XCTAssertNil(m.current)
        m.query = ""
        XCTAssertEqual(m.current?.id, 1)
    }

    func testPartialRowIsCenteredAboveTheTwoMostRecentWindows() {
        let rows = DockWindowGallery.rows(Array(windows.prefix(3)), columns: 2)
        XCTAssertEqual(rows.map { $0.map(\.id) }, [[6], [1, 4]])
        XCTAssertTrue(DockWindowGallery.rows([], columns: 2).isEmpty)
    }

    func testHoverMovesPreviewAndIgnoresLateExitFromPreviousWindow() {
        let model = DockGalleryModel(name: "Test", icon: NSImage(), windows: windows, columns: 2)
        var history: [Int?] = []
        model.onHighlight = { history.append($0?.id) }
        model.hover(1, inside: true)
        model.hover(4, inside: true)
        model.hover(1, inside: false)
        XCTAssertEqual(model.highlighted, 4)
        model.hover(4, inside: false)
        XCTAssertNil(model.highlighted)
        model.query = "abril"
        XCTAssertEqual(model.highlighted, 8)
        model.query = "no matches"
        XCTAssertNil(model.highlighted)
        XCTAssertEqual(history, [1, 4, nil, 8, nil])
    }

    func testLargePreviewRespectsMonitorAndImageAspect() {
        let screen = CGRect(x: -1920, y: -980, width: 1920, height: 1080)
        for size in [CGSize(width: 300, height: 500), CGSize(width: 3440, height: 1440)] {
            for icon in [CGPoint(x: -1100, y: -956), CGPoint(x: -1890, y: -420), CGPoint(x: -40, y: -490)] {
                let gallery = CGRect(x: icon.x - 220, y: icon.y, width: 440, height: 380)
                let rect = DockWindowPeek.imageFrame(size: size, screen: screen, gallery: gallery)
                XCTAssertTrue(screen.contains(rect))
                XCTAssertEqual(rect.width / rect.height, size.width / size.height, accuracy: 0.01)
            }
        }
    }

    func testDwellCancelsOnMovementAndFiresJustOncePerStop() {
        var hover = DockHover()
        let cursor = CGPoint(x: 300, y: 41)
        XCTAssertFalse(hover.sample(cursor, time: 0))
        XCTAssertFalse(hover.sample(cursor, time: 0.23))
        XCTAssertFalse(hover.sample(.zero, time: 0.4))
        XCTAssertTrue(hover.sample(CGPoint(x: 1, y: 2), time: 0.89))
        XCTAssertFalse(hover.sample(.zero, time: 2))
        XCTAssertFalse(hover.sample(nil, time: 3))
        XCTAssertFalse(hover.sample(cursor, time: 4))
        hover.suppress(at: cursor)
        XCTAssertFalse(hover.sample(cursor, time: 5))
        XCTAssertFalse(hover.sample(.zero, time: 6))
        XCTAssertTrue(hover.sample(.zero, time: 7))
    }

    func testDockHoverSkipsFrontmostAppEvenWhenActivationFlagLags() throws {
        let background = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first)
        XCTAssertTrue(DockWindowFinder.canPreview(background, frontmost: .current))
        XCTAssertFalse(DockWindowFinder.canPreview(background, frontmost: background))
        XCTAssertTrue(DockWindowFinder.canPreview(background, frontmost: .current))
    }

    func testForegroundAppCannotPresentDelayedDockSnapshot() throws {
        let active = try XCTUnwrap(NSWorkspace.shared.frontmostApplication)
        let screen = try XCTUnwrap(NSScreen.main)
        let finder = DockWindowFinder()
        defer { finder.stop() }
        let snapshot = DockWindowFinder.Snapshot(app: active, rect: .zero, items: windows,
                                                 targets: [:], capture: false)
        let previousPanels = NSApp.windows.filter { $0.isVisible && $0 is NSPanel }
        finder.present(snapshot, screen: screen)
        XCTAssertEqual(NSApp.windows.filter { $0.isVisible && $0 is NSPanel }, previousPanels)
        XCTAssertNil(finder.visiblePreview)
    }

    func testDockClickRearmsHoverForBackgroundApps() {
        let p = CGPoint(x: 401, y: 25)
        var hover = DockHover()
        hover.suppress(at: p)
        hover.leftClickEnded()
        XCTAssertFalse(hover.sample(p, time: 1))
        XCTAssertFalse(hover.sample(p, time: 1.18))
        XCTAssertTrue(hover.sample(p, time: 1.27))
        XCTAssertFalse(hover.sample(p, time: 1.36))
        hover.suppress(at: p)
        XCTAssertFalse(hover.sample(p, time: 2))
    }

    func testTransientDockMissRetriesOnceAndEscapeCancelsIt() {
        var hover = DockHover()
        let p = CGPoint(x: 200, y: 20)
        XCTAssertFalse(hover.sample(p, time: 0))
        XCTAssertTrue(hover.sample(p, time: 0.27))
        hover.missed(at: 0.28)
        XCTAssertFalse(hover.sample(p, time: 0.36))
        XCTAssertTrue(hover.sample(p, time: 0.45))
        hover.missed(at: 0.46)
        XCTAssertFalse(hover.sample(p, time: 0.9))
        hover.moved(to: .zero, time: 1)
        XCTAssertTrue(hover.sample(.zero, time: 1.1))
        hover.missed(at: 1.11)
        hover.suppress(at: .zero)
        XCTAssertFalse(hover.sample(.zero, time: 2))
    }

    func testDockPreviewAtNormalPollingCadence() {
        var hover = DockHover()
        // Simulate moving over icons, followed by a pause on the last one.
        for i in 0...10 {
            let point = CGPoint(x: 20 * i, y: 30)
            XCTAssertFalse(hover.sample(point, time: Double(i) * 0.09))
        }
        let stop = CGPoint(x: 201, y: 30)
        XCTAssertFalse(hover.sample(stop, time: 0.99))
        XCTAssertFalse(hover.sample(stop, time: 1.08))
        XCTAssertTrue(hover.sample(stop, time: 1.17))
        XCTAssertFalse(hover.sample(stop, time: 1.26))
    }

    func testSwitchingIconsWorksEvenIfPointerStopsImmediatelyOverNextApp() {
        var hover = DockHover()
        let next = CGPoint(x: 250, y: 33)
        hover.moved(to: next, time: 1)
        XCTAssertFalse(hover.sample(next, time: 1.04))
        XCTAssertTrue(hover.sample(next, time: 1.09))
        XCTAssertFalse(hover.sample(next, time: 1.4))
        hover.suppress(at: next)
        XCTAssertFalse(hover.sample(next, time: 2))
        XCTAssertFalse(hover.sample(.zero, time: 2.1))
        XCTAssertFalse(hover.sample(.zero, time: 2.2))
        XCTAssertTrue(hover.sample(.zero, time: 2.37))
    }

    func testRapidPointerTransitDoesNotTriggerIntermediateIcons() {
        var hover = DockHover()
        hover.moved(to: .zero, time: 0)
        for i in 1...5 {
            XCTAssertFalse(hover.sample(CGPoint(x: 34 * i, y: 0), time: Double(i) * 0.05))
        }
        XCTAssertTrue(hover.sample(CGPoint(x: 170, y: 0), time: 0.34))
    }

    func testDockEdgesOnOffsetDisplaysAreAccessibleAndDoNotCoverTheIcon() {
        for screen in [CGRect(x: -1525, y: 1012, width: 1920, height: 1080),
                       CGRect(x: 395, y: 982, width: 3440, height: 1440),
                       CGRect(x: 0, y: 0, width: 1512, height: 982)] {
            let visible = screen.insetBy(dx: 8, dy: 35)
            let icons = [CGPoint(x: screen.minX + 120, y: screen.minY + 5),
                         CGPoint(x: screen.minX + 5, y: screen.midY),
                         CGPoint(x: screen.maxX - 62, y: screen.midY)]
            for origin in icons {
                let icon = CGRect(origin: origin, size: CGSize(width: 54, height: 54))
                for count in [1, 2, 4, 12, 100] {
                    let layout = DockGalleryLayout(icon: icon, screen: screen, visible: visible, count: count)
                    XCTAssertTrue(visible.contains(layout.frame))
                    XCTAssertFalse(layout.frame.intersects(icon))
                    XCTAssertTrue(layout.bridge.intersects(layout.frame))
                    XCTAssertTrue(layout.bridge.contains(icon))
                    XCTAssertTrue(layout.dockBand.contains(icon))
                    XCTAssertTrue((1...3).contains(layout.columns))
                }
            }
        }
    }
}
