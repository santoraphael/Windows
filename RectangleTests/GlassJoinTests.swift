import AppKit
import XCTest
@testable import Rectangle

final class GlassJoinTests: XCTestCase {
    private let screen = CGRect(x: -1440, y: -120, width: 1440, height: 900)
    private let left = CGRect(x: -1380, y: -60, width: 580, height: 460)
    private let right = CGRect(x: -736, y: 10, width: 400, height: 340)

    private func info(_ id: CGWindowID, _ frame: CGRect) -> WindowInfo {
        .init(id: id, level: 0, frame: frame, pid: pid_t(id), processName: nil)
    }

    func testSpringStaysInsideDisplayAtRightAndBottomEdges() {
        let start = CGRect(x: -1340, y: 290, width: 500, height: 280)
        let end = CGRect(x: -1400, y: 262, width: 1400, height: 280)
        let sample = GlassJoin.interpolate(start, end, 1.02, screen: screen)
        XCTAssertTrue(screen.contains(sample))
        XCTAssertEqual(sample.width, end.width)
        XCTAssertLessThan(sample.minY, end.minY)
        let bottom = CGRect(x: -1250, y: 160, width: 500, height: 620)
        XCTAssertTrue(screen.contains(GlassJoin.interpolate(start, bottom, 1.02, screen: screen)))
    }

    func testApproachFusionAndSeparation() throws {
        for distance: CGFloat in [114, 100, 69, 68, 40, 12, 0, -12, -20] {
            let moving = right.offsetBy(dx: distance - 64, dy: 0)
            let plan = GlassJoin.nearest(moving: info(2, moving), windows: [info(1, left)], screen: screen)
            if distance > 112 || distance < -18 { XCTAssertNil(plan); continue }
            XCTAssertEqual(plan?.connected, distance <= 68)
            let surface = GlassSurface(frames: [moving, left], vertical: false)
            XCTAssertFalse(surface.material.contains(left.centerPoint))
            XCTAssertFalse(surface.material.contains(moving.centerPoint))
            if distance >= 12 {
                let mid = CGPoint(x: left.maxX + distance / 2, y: moving.midY)
                XCTAssertEqual(surface.material.contains(mid), distance <= 68, "distance \(distance)")
            }
        }
    }

    func testScreenLimitsAndMinimumsBeforeMovingAnything() throws {
        let plan = try XCTUnwrap(GlassJoin.nearest(moving: info(2, right), windows: [info(1, left)], screen: screen))
        XCTAssertEqual(plan.destinations(), [CGRect(x: -788, y: -60, width: 400, height: 460), left])
        let expanded = try XCTUnwrap(plan.destinations(minimums: [1: CGSize(width: 580, height: 400),
                                                                 2: CGSize(width: 560, height: 480)]))
        XCTAssertEqual(expanded[0].size, CGSize(width: 560, height: 480))
        XCTAssertEqual(expanded[1].size, CGSize(width: 580, height: 480))
        XCTAssertNil(plan.destinations(minimums: [1: CGSize(width: 880, height: 400),
                                                2: CGSize(width: 560, height: 300)]))
        XCTAssertNil(plan.destinations(minimums: [2: CGSize(width: 300, height: 901)]))
        let before = CGRect(x: -1438, y: 10, width: 650, height: 340)
        let reverse = try XCTUnwrap(GlassJoin.nearest(moving: info(1, before), windows: [info(2, right)], screen: screen))
        XCTAssertTrue(reverse.before)
        XCTAssertEqual(reverse.destinations()?.first?.maxX, right.minX - GlassJoin.gap)
    }

    func testThreeWindowsWorkOnBothAxesAndFitVisibleFrame() throws {
        for transpose in [true, false] {
            func axis(_ r: CGRect) -> CGRect { GlassJoin.axis(r, transpose) }
            let area = axis(screen)
            let a = info(1, axis(left))
            let b = info(2, axis(CGRect(x: -788, y: -60, width: 400, height: 460)))
            let c = info(3, axis(CGRect(x: -740, y: 441, width: 330, height: 390)))
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: c, windows: [c, a, b], screen: area))
            XCTAssertEqual(plan.sibling?.id, a.id)
            let frames = try XCTUnwrap(plan.destinations())
            XCTAssertTrue(GlassGroup.intact(frames))
            XCTAssertTrue(frames.allSatisfy { area.contains($0) })
            XCTAssertEqual(axis(frames[2]).maxY, screen.maxY)
            XCTAssertEqual(axis(frames[0]).height, axis(frames[1]).height)
            XCTAssertEqual(axis(frames[0]).width, axis(b.frame).width)
            var broken = frames
            broken[0].origin.x += 80
            XCTAssertFalse(GlassGroup.intact(broken))
            let glass = GlassSurface(frames: frames, vertical: plan.vertical)
            XCTAssertTrue(frames.allSatisfy { !glass.material.contains($0.centerPoint) })
        }
    }

    func testOcclusionAndCornerPassesDontJoin() {
        let covered = info(3, CGRect(x: -1050, y: -110, width: 600, height: 700))
        XCTAssertNil(GlassJoin.nearest(moving: info(2, right), windows: [covered, info(1, left)], screen: screen))
        XCTAssertNil(GlassJoin.nearest(moving: info(2, right.offsetBy(dx: 0, dy: 300)),
                                       windows: [info(1, left)], screen: screen))
    }

    func testSpringTracksSampledVideoAndEndsExactly() {
        XCTAssertEqual(GlassJoin.progress(0), 0)
        XCTAssertEqual(GlassJoin.progress(0.1), 0.47, accuracy: 0.05)
        XCTAssertEqual(GlassJoin.progress(0.33), 1.024, accuracy: 0.005)
        XCTAssertEqual(GlassJoin.progress(0.5), 1)
    }

    @MainActor func testLivePanelsAndOverlay() throws {
        let area = try XCTUnwrap(NSScreen.main).visibleFrame.screenFlipped
        let a = CGRect(x: area.minX + 60, y: area.minY + 45, width: 350, height: 285)
        let b = CGRect(x: a.maxX + 45, y: a.minY + 50, width: 250, height: 185)
        let c = CGRect(x: a.maxX + 25, y: a.maxY + 55, width: 190, height: 160)
        let panels = [a, b, c].map { r -> NSWindow in
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.title = "Windows · Encaixe de vidro"
            w.setFrame(r.screenFlipped, display: true)
            w.orderFront(nil)
            return w
        }
        let overlay = GlassOverlay()
        defer { overlay.hide(); panels.forEach { $0.close() } }
        for i in [1, 2] {
            let items = panels.prefix(i+1).enumerated().map { info(CGWindowID($0.offset), $0.element.frame.screenFlipped) }
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: items[i], windows: items, screen: area))
            let targets = try XCTUnwrap(plan.destinations())
            for t in [0, 0.1, 0.17, 0.33, 0.5] {
                let frames = zip(plan.members, targets).map { GlassJoin.interpolate($0.frame, $1, GlassJoin.progress(t)) }
                for (m, f) in zip(plan.members, frames) { panels[Int(m.id)].setFrame(f.screenFlipped, display: true) }
                overlay.show(frames, vertical: plan.vertical)
            }
            XCTAssertTrue(GlassGroup.intact(panels.prefix(i+1).map { $0.frame.screenFlipped }))
        }
    }
}

extension GlassJoinTests {
    func testOversizedWindowsOnThreeDisplaysInEveryDirection() throws {
        let screens = [CGRect(x: 0, y: 34, width: 1512, height: 886),
                       CGRect(x: 0, y: -1440, width: 3440, height: 1440),
                       CGRect(x: -1920, y: 0, width: 1920, height: 1080)]
        for screen in screens {
            for vertical in [false, true] {
                for reverse in [false, true] {
                    let area = GlassJoin.axis(screen, vertical)
                    let w = area.width, h = area.height
                    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
                        GlassJoin.axis(CGRect(x: area.minX + (reverse ? w - x - width : x),
                                              y: area.minY + y, width: width, height: height), vertical)
                    }
                    let a = rect(0, 0, w * 0.42, h * 0.7), b = rect(w * 0.42 + 36, h * 0.1, w * 0.34, h * 0.5)
                    let tall = rect(0, 0, w * 0.42, h * 1.2)
                    let cases = [(a, b), (tall, b), (a, rect(w * 0.42 + 36, 0, w * 0.34, h * 1.2)),
                                 (a, rect(w * 0.42 + 36, h * 0.16, w * 0.34, h * 1.82)),
                                 (a, rect(w * 0.42 + 36, 0, w * 1.35, h * 0.5)),
                                 (rect(0, 0, w * 0.23, h * 0.7), rect(w * 0.23 + 36, 0, w * 1.2, h * 0.5)),
                                 (rect(-w * 0.78, 0, w * 1.2, h * 0.7), b),
                                 (tall, rect(w * 0.42 + 36, 0, w * 0.34, h * 1.2)),
                                 (a, rect(w * 0.42 + 36, 0, w * 0.72, h * 0.5)),
                                 (rect(0, -30, w * 0.42, h * 0.7), b)]
                    for (target, moved) in cases {
                        let plan = try XCTUnwrap(GlassJoin.nearest(moving: info(2, moved),
                            windows: [info(1, target)], screen: screen))
                        XCTAssertTrue(plan.connected)
                        let frames = try XCTUnwrap(plan.destinations())
                        XCTAssertTrue(frames.allSatisfy { screen.contains($0) })
                        XCTAssertTrue(GlassGroup.intact(frames))
                    }
                }
            }
        }
    }

    func testCoveredScreenCanSplitAtPointerAndRefusesImpossibleMinimum() throws {
        let large = screen.insetBy(dx: -180, dy: -100)
        let plan = try XCTUnwrap(GlassJoin.nearest(moving: info(2, large), windows: [info(1, screen)],
            screen: screen, pointer: CGPoint(x: screen.maxX - 42, y: screen.midY)))
        XCTAssertTrue(plan.connected)
        XCTAssertFalse(plan.before)
        let frames = try XCTUnwrap(plan.destinations())
        XCTAssertTrue(GlassGroup.intact(frames))
        XCTAssertEqual(frames[0].width, frames[1].width)
        XCTAssertNil(plan.destinations(minimums: [1: CGSize(width: 1100, height: 250),
                                                 2: CGSize(width: 600, height: 100)]))
    }
}

extension GlassJoinTests {
    func testDropWideTerminalOnFullHeightBrowser() throws {
        let hdmi = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let bots = info(1, CGRect(x: -1920, y: -908, width: 1323, height: 1080))
        let chrome = info(2, CGRect(x: -585, y: -908, width: 585, height: 1080))
        let background = info(4, CGRect(x: -960, y: -908, width: 960, height: 1080))
        for y: CGFloat in [-362, -250, -100, 110] {
            let terminal = info(3, CGRect(x: -969, y: y - 16, width: 877, height: 499))
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: terminal,
                windows: [terminal, bots, chrome, background], screen: hdmi, pointer: CGPoint(x: -530, y: y)))
            XCTAssertTrue(plan.fillsColumn && plan.connected && !plan.before)
            XCTAssertEqual(plan.members.map(\.id), [3, 2, 1])
            let frames = try XCTUnwrap(plan.destinations())
            XCTAssertEqual(frames[0], CGRect(x: -585, y: -362, width: 585, height: 534))
            XCTAssertEqual(frames[2], bots.frame)
            var actual = frames
            actual[0].size = CGSize(width: 583, height: 529)
            let fitted = try XCTUnwrap(plan.refit(frames, actual: actual, minimums: [:]))
            XCTAssertEqual(fitted, [CGRect(x: -583, y: -357, width: 583, height: 529),
                                    CGRect(x: -583, y: -908, width: 583, height: 539),
                                    CGRect(x: -1920, y: -908, width: 1325, height: 1080)])
            XCTAssertTrue(GlassGroup.intact(fitted))
            XCTAssertNil(plan.refit(frames, actual: actual, minimums: [2: CGSize(width: 585, height: 100)]))
            actual[0].size.width += 100
            XCTAssertNil(plan.refit(frames, actual: actual, minimums: [:]))
        }
    }

    func testReturnTerminalToExistingSlotAndRespectForeground() throws {
        let hdmi = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let bots = info(1, CGRect(x: -1920, y: -908, width: 1318, height: 1080))
        let chrome = info(2, CGRect(x: -590, y: -908, width: 590, height: 539))
        let terminal = info(3, CGRect(x: -720, y: -282, width: 590, height: 529))
        let background = info(4, CGRect(x: -960, y: -908, width: 960, height: 1080))
        let point = CGPoint(x: -425, y: -266)
        let plan = try XCTUnwrap(GlassJoin.nearest(moving: terminal, windows: [chrome, bots, background],
                                                   screen: hdmi, pointer: point))
        XCTAssertEqual(plan.destinations(), [CGRect(x: -590, y: -357, width: 590, height: 529),
                                              chrome.frame, bots.frame])
        let covering = info(5, CGRect(x: -570, y: -310, width: 480, height: 230))
        let blocked = GlassJoin.nearest(moving: terminal, windows: [covering, chrome, bots, background],
                                        screen: hdmi, pointer: point)
        XCTAssertNotEqual(blocked?.anchor.id, chrome.id)
    }
}

extension GlassJoinTests {
    func testClosingOrDetachingEveryTileFillsOnlyItsVacancy() throws {
        let full = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let large = CGRect(x: -1920, y: -908, width: 1143, height: 1080)
        let browser = CGRect(x: -765, y: -908, width: 765, height: 794)
        let terminal = CGRect(x: -765, y: -102, width: 765, height: 274)
        for transpose in [false, true] {
            for mirror in [false, true] {
                func orient(_ r: CGRect) -> CGRect {
                    var x = r
                    if mirror { x.origin.x = full.minX + full.maxX - r.maxX }
                    return GlassJoin.axis(x, transpose)
                }
                let frames = [terminal, large, browser].map(orient)
                let column = orient(browser.union(terminal))
                let pair = try XCTUnwrap(GlassGroup.filling(frames, removing: 0))
                XCTAssertEqual(pair, [orient(large), column])
                XCTAssertEqual(GlassGroup.filling(frames, removing: 2), [column, orient(large)])
                XCTAssertEqual(GlassGroup.filling(pair, removing: 0), [orient(full)])
                XCTAssertEqual(GlassGroup.filling(pair, removing: 1), [orient(full)])
                let expanded = [terminal, browser].map {
                    orient(CGRect(x: full.minX, y: $0.minY, width: full.width, height: $0.height))
                }
                XCTAssertEqual(GlassGroup.filling(frames, removing: 1), expanded)
                XCTAssertTrue(GlassGroup.intact(expanded))
            }
        }
    }

    func testDoNotFillAnUnrelatedGapOrStaleLayout() {
        let a = CGRect(x: 0, y: 0, width: 800, height: 900)
        let b = CGRect(x: 812, y: 0, width: 400, height: 444)
        let c = CGRect(x: 812, y: 456, width: 400, height: 444)
        XCTAssertNil(GlassGroup.filling([a, b], removing: 0))
        XCTAssertNil(GlassGroup.filling([a, b, c.offsetBy(dx: 46, dy: 0)], removing: 0))
        XCTAssertNil(GlassGroup.filling([a, b, c], removing: 3))
        XCTAssertNil(GlassGroup.filling([a, b, .null], removing: 0))
    }
}

extension GlassJoinTests {
    func testChromeAboveSpotifyWithUnreportedMinimum() throws {
        let area = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let large = info(1, CGRect(x: -1920, y: -908, width: 1108, height: 1080))
        let spotify = info(2, CGRect(x: -800, y: -908, width: 800, height: 1080))
        let chrome = info(3, CGRect(x: -970, y: -880, width: 949, height: 1016))
        let plan = try XCTUnwrap(GlassJoin.nearest(moving: chrome, windows: [chrome, spotify, large],
            screen: area, pointer: CGPoint(x: -400, y: -864)))
        XCTAssertEqual(plan.anchor.id, spotify.id)
        XCTAssertTrue(plan.before)
        let first = try XCTUnwrap(plan.destinations())
        var actual = first
        actual[1].size.height = 600
        var limits = [CGWindowID: CGSize]()
        let result = try XCTUnwrap(plan.fitRefusedSizes(first, actual: actual, minimums: &limits))
        XCTAssertEqual(result, [CGRect(x: -800, y: -908, width: 800, height: 468),
                                CGRect(x: -800, y: -428, width: 800, height: 600), large.frame])
        XCTAssertEqual(limits[2], CGSize(width: 0, height: 600))
        XCTAssertTrue(GlassGroup.intact(result))
        actual[0].size.height = 550
        XCTAssertNil(plan.fitRefusedSizes(result, actual: actual, minimums: &limits))
    }
}

extension GlassJoinTests {
    func testTerminalProtrudingBelowHDMIRetriesBeforeInferringMinimum() throws {
        let area = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let bots = info(1, CGRect(x: -1920, y: -908, width: 1108, height: 1080))
        let chrome = info(2, CGRect(x: -800, y: -908, width: 800, height: 877))
        for y: CGFloat in [-341, 4] {
            let terminal = info(3, CGRect(x: -821, y: y - 16, width: 821, height: 709))
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: terminal, windows: [terminal, chrome, bots],
                screen: area, pointer: CGPoint(x: -550, y: y)))
            XCTAssertEqual(plan.members.map(\.id), [3, 2, 1])
            let first = try XCTUnwrap(plan.destinations())
            XCTAssertEqual(first[0], CGRect(x: -800, y: -19, width: 800, height: 191))
            let refused = CGRect(origin: first[0].origin, size: terminal.frame.size)
            let retry = try XCTUnwrap(plan.retryInsideDisplay(first[0], actual: refused))
            XCTAssertEqual(retry.size, first[0].size)
            XCTAssertTrue(area.insetBy(dx: 24, dy: 24).contains(retry))
            XCTAssertNil(plan.retryInsideDisplay(first[0], actual: first[0]))
            XCTAssertNil(plan.retryInsideDisplay(first[0], actual: refused.offsetBy(dx: -21, dy: -518)))
            var actual = first
            actual[0].size.height = 184
            let result = try XCTUnwrap(plan.refit(first, actual: actual, minimums: [:]))
            XCTAssertEqual(result, [CGRect(x: -800, y: -12, width: 800, height: 184),
                                    CGRect(x: -800, y: -908, width: 800, height: 884), bots.frame])
            XCTAssertTrue(GlassGroup.intact(result))
        }
    }
}

extension GlassJoinTests {
    func testGlassApproachesAndFusesAcrossFittedColumnWithoutMovingSibling() throws {
        let hdmi = CGRect(x: -1920, y: -908, width: 1920, height: 1080)
        let large = info(1, CGRect(x: -1920, y: -908, width: 1108, height: 1080))
        let chrome = info(2, CGRect(x: -800, y: -908, width: 800, height: 1080))
        for y: CGFloat in [-780, -300] {
            let moving = info(3, CGRect(x: -821, y: y - 16, width: 821, height: 709))
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: moving, windows: [moving, chrome, large],
                screen: hdmi, pointer: CGPoint(x: -460, y: y)))
            XCTAssertTrue(plan.usesFittedPreview)
            let frames = try XCTUnwrap(plan.destinations())
            var previous = CGFloat.infinity
            for t: TimeInterval in [0, 0.07, 0.12, 0.16, 0.22, 0.28, 0.3] {
                let shown = plan.approachFrames(frames, elapsed: t)
                let top = shown[plan.before ? 0 : 1], bottom = shown[plan.before ? 1 : 0]
                let gap = bottom.minY - top.maxY
                XCTAssertLessThan(gap, previous)
                XCTAssertEqual(shown[2], large.frame)
                XCTAssertEqual(top.minY, hdmi.minY)
                XCTAssertEqual(bottom.maxY, hdmi.maxY, accuracy: 0.01)
                let shape = GlassSurface(frames: shown, vertical: true)
                let center = CGPoint(x: top.midX, y: top.maxY + gap / 2)
                XCTAssertEqual(shape.material.contains(center), gap <= GlassJoin.contact)
                XCTAssertFalse(shape.material.contains(top.centerPoint))
                XCTAssertFalse(shape.material.contains(bottom.centerPoint))
                previous = gap
            }
            XCTAssertEqual(plan.approachFrames(frames, elapsed: GlassJoin.approachDuration), frames)
            XCTAssertEqual(plan.destinations(), frames)
        }
    }

    func testFastSideContactUsesOnlyFacingEdgesAndPreservesNaturalApproach() throws {
        for reverse in [true, false] {
            let a = info(1, left)
            let b = info(2, right.offsetBy(dx: -40, dy: 0))
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: reverse ? a : b,
                windows: [a,b], screen: screen))
            let frames = plan.members.map(\.frame)
            let separated = plan.approachFrames(frames, elapsed: 0.08)
            let l = separated[reverse ? 0 : 1], r = separated[reverse ? 1 : 0]
            XCTAssertEqual(l.minX, a.frame.minX)
            XCTAssertEqual(r.maxX, b.frame.maxX, accuracy: 0.01)
            XCTAssertGreaterThan(r.minX - l.maxX, GlassJoin.contact)
            XCTAssertEqual(plan.approachFrames(frames, elapsed: 0.25), frames)
            let natural = [a.frame, b.frame.offsetBy(dx: 72, dy: 0)]
            XCTAssertEqual(plan.approachFrames(reverse ? natural : natural.reversed(), elapsed: 0.12),
                           reverse ? natural : natural.reversed())
        }
    }
}
