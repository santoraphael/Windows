import AppKit
import XCTest
@testable import Rectangle

final class SharedDividerTests: XCTestCase {
    let screen = CGRect(x: -1920, y: -100, width: 1920, height: 1080)
    let left = CGRect(x: -1920, y: -70, width: 960, height: 1050)
    let right = CGRect(x: -960, y: -70, width: 960, height: 1050)
    let seam = CGPoint(x: -960, y: 300)

    func window(_ id: CGWindowID, _ frame: CGRect) -> WindowInfo {
        WindowInfo(id: id, level: 0, frame: frame, pid: pid_t(id), processName: nil)
    }
    var pair: SharedDivider {
        SharedDivider(first: window(1, left), second: window(2, right), stacked: false)
    }

    func testBothSidesOfSeamOnSecondaryDisplay() throws {
        for x in [-967, -960, -953] {
            let match = try XCTUnwrap(SharedDivider.find(at: CGPoint(x: x, y: 240),
                windows: [window(2, right), window(1, left)], screen: screen, eventWindow: x < -960 ? 1 : 2))
            XCTAssertEqual(match.first.id, 1)
            XCTAssertFalse(match.stacked)
            let larger = CGRect(x: -1920, y: -70, width: 1200, height: 1050)
            let smaller = CGRect(x: -720, y: -70, width: 720, height: 1050)
            XCTAssertEqual(match.driver(larger, right), true)
            XCTAssertEqual(match.driver(left, smaller), false)
            XCTAssertEqual(match.neighbor(of: larger, firstSide: true, minimum: .zero), smaller)
            XCTAssertEqual(match.neighbor(of: smaller, firstSide: false, minimum: .zero), larger)
        }
    }

    func testRejectsUnrelatedEdgesAndOccludedWindows() {
        let windows = [window(1, left), window(2, right)]
        for p in [CGPoint(x: -1400, y: 250), CGPoint(x: -960, y: -68), CGPoint(x: -960, y: 979)] {
            XCTAssertNil(SharedDivider.find(at: p, windows: windows, screen: screen, eventWindow: nil))
        }
        let cover = window(3, CGRect(x: -1100, y: 100, width: 440, height: 400))
        XCTAssertNil(SharedDivider.find(at: seam, windows: [cover] + windows, screen: screen, eventWindow: 3))
        XCTAssertNil(SharedDivider.find(at: seam, windows: windows, screen: screen, eventWindow: 99))
        XCTAssertNil(SharedDivider.find(at: seam, windows: windows, screen: right, eventWindow: nil))
        for mismatch in [right.offsetBy(dx: 8, dy: 0), right.offsetBy(dx: -8, dy: 0), right.offsetBy(dx: 0, dy: -40)] {
            XCTAssertNil(SharedDivider.find(at: seam, windows: [windows[0],window(2, mismatch)], screen: screen, eventWindow: nil))
        }
    }

    func testARegularMoveOrCornerResizeDoesNotCount() {
        XCTAssertNil(pair.driver(left, right))
        XCTAssertNil(pair.driver(left.offsetBy(dx: 2, dy: 0), right.offsetBy(dx: 2, dy: 0)))
        for f in [left.offsetBy(dx: 23, dy: 0), left.insetBy(dx: 0, dy: 45), CGRect.null] {
            XCTAssertNil(pair.neighbor(of: f, firstSide: true, minimum: .zero))
        }
    }

    func testPreservesGapAndNoDriftThroughRepeatedResizing() throws {
        let smaller = CGRect(x: -959, y: -70, width: 959, height: 1050)
        let divider = try XCTUnwrap(SharedDivider.find(at: seam, windows: [window(1,left), window(2,smaller)],
                                                       screen: screen, eventWindow: 1))
        for x in stride(from: -1500, through: -400, by: 5) {
            let frame = CGRect(x: -1920, y: -70, width: 1920+x, height: 1050)
            let result = try XCTUnwrap(divider.neighbor(of: frame, firstSide: true, minimum: .zero))
            XCTAssertEqual(result.minX - frame.maxX, 1)
            XCTAssertEqual(result.maxX, 0)
            XCTAssertEqual(divider.neighbor(of: result, firstSide: false, minimum: .zero), frame)
        }
    }

    func testVerticalStackAndMinimumHeight() throws {
        let top = CGRect(x: -1920, y: -70, width: 1920, height: 525)
        let bottom = top.offsetBy(dx: 0, dy: 525)
        let divider = try XCTUnwrap(SharedDivider.find(at: CGPoint(x: -300, y: 455),
            windows: [window(1, top), window(2, bottom)], screen: screen, eventWindow: 1))
        XCTAssertTrue(divider.stacked)
        let moved = CGRect(x: -1920, y: -70, width: 1920, height: 900)
        let neighbor = try XCTUnwrap(divider.neighbor(of: moved, firstSide: true, minimum: CGSize(width: 500, height: 260)))
        XCTAssertEqual(neighbor, CGRect(x: -1920, y: 720, width: 1920, height: 260))
        XCTAssertEqual(divider.neighbor(of: neighbor, firstSide: false, minimum: .zero)?.height, 790)
    }
}

extension SharedDividerTests {
    /// Native AppKit sizing on hidden windows. Geometry uses the same global
    /// coordinate convention as the fake server feed. No external app access.
    private final class TestWindow: AccessibilityElement {
        let native: NSWindow
        var writes = 0
        var floorWidth: CGFloat = 0
        var step: CGFloat = 1
        var rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero
        override func setDividerFrame(_ target: CGRect, from before: CGRect, anchor: (CGRect) -> CGRect) -> CGRect {
            var result = target
            func quantize(_ value: CGFloat, from old: CGFloat) -> CGFloat {
                old + ((value - old) / step).rounded(rounding) * step
            }
            result.size.width = max(floorWidth, quantize(target.width, from: before.width))
            result.size.height = quantize(target.height, from: before.height)
            setImmediateFrame(anchor(result), from: before, sizeFirst: true)
            return frame
        }
        init(_ frame: CGRect) {
            native = NSWindow(contentRect: frame, styleMask: [.borderless, .resizable],
                              backing: .buffered, defer: true)
            native.isReleasedWhenClosed = false
            super.init(AXUIElementCreateApplication(getpid()))
        }
        override var frame: CGRect { native.frame }
        override var minimumSize: CGSize? { nil }
        override func setImmediateFrame(_ target: CGRect, from before: CGRect, sizeFirst: Bool,
                                        placement: ImmediateWindowPlacement? = nil) {
            writes += 1
            var result = target
            result.size.width = max(result.width, floorWidth)
            native.setFrame(result, display: false)
        }
    }

    private func makeSession(_ a: TestWindow, _ b: TestWindow) -> SharedDividerDrag {
        let windows: [CGWindowID: TestWindow] = [1:a, 2:b]
        return SharedDividerDrag(pair: pair, readFrame: { windows[$0]?.frame }, lookup: { w,_ in windows[w.id] })
    }

    func testNativeFramesFollowBothDirectionsAndReturnToStart() {
        let a = TestWindow(left), b = TestWindow(right)
        let drag = makeSession(a, b)
        for width in [1080, 1300, 790, 960] {
            a.native.setFrame(CGRect(x: -1920, y: -70, width: width, height: 1050), display: false)
            drag.update(final: false)
            XCTAssertEqual(a.frame.maxX, b.frame.minX)
            XCTAssertEqual(b.frame.maxX, right.maxX)
            XCTAssertEqual(a.frame.width+b.frame.width, 1920)
        }
        XCTAssertEqual(a.writes, 0)
        XCTAssertEqual(b.writes, 4)
        XCTAssertEqual(b.frame, right)
        let reverse = makeSession(a, b)
        b.native.setFrame(CGRect(x: -1200, y: -70, width: 1200, height: 1050), display: false)
        reverse.update(final: true)
        XCTAssertEqual(a.frame.width, 720)
        XCTAssertEqual(a.frame.minX, left.minX)
        XCTAssertEqual(b.writes, 4)
    }

    func testUnreportedMinimumIsReconciledAfterMouseUp() {
        let a = TestWindow(left), b = TestWindow(right)
        b.floorWidth = 680
        let drag = makeSession(a, b)
        a.native.setFrame(CGRect(x: -1920, y: -70, width: 1400, height: 1050), display: false)
        drag.update(final: false)
        XCTAssertEqual(a.writes, 0)
        XCTAssertEqual(b.frame.maxX, 0)
        XCTAssertEqual(b.frame.width, 680)
        drag.update(final: true)
        XCTAssertEqual(a.frame.width, 1240)
        XCTAssertEqual(a.frame.maxX, b.frame.minX)
        XCTAssertEqual(a.writes, 1)
    }

    func testCancelledAndUnrelatedChangesNeverWrite() {
        let a = TestWindow(left), b = TestWindow(right)
        let drag = makeSession(a, b)
        a.native.setFrame(left.offsetBy(dx: 100, dy: 0), display: false)
        drag.update(final: false)
        a.native.setFrame(CGRect(x: -1920, y: -70, width: 1200, height: 1050), display: false)
        drag.cancel()
        drag.update(final: true)
        XCTAssertEqual(b.writes, 0)
        let changed = makeSession(a,b)
        b.native.setFrame(right.offsetBy(dx: 20, dy: 0), display: false)
        changed.update(final: true)
        XCTAssertEqual(b.writes, 0)
        XCTAssertEqual(a.writes, 0)
    }
}

extension SharedDividerTests {
    private var tiles: [CGRect] {
        [CGRect(x: 100, y: 100, width: 460, height: 800),
         CGRect(x: 572, y: 100, width: 328, height: 394),
         CGRect(x: 572, y: 506, width: 328, height: 394)]
    }
    private var display: CGRect { CGRect(x: 0, y: 0, width: 1000, height: 1000) }

    private func tilesInfo(_ frames: [CGRect]) -> [WindowInfo] {
        frames.enumerated().map { window(CGWindowID($0.offset + 1), $0.element) }
    }

    func testThreeWindowsFollowFromEverySideAndOrientation() throws {
        for stacked in [false, true] {
            for mirrored in [false, true] {
                func orient(_ frame: CGRect) -> CGRect {
                    var f = frame
                    if mirrored { f.origin.x = display.maxX - f.maxX }
                    return stacked ? CGRect(x: f.minY, y: f.minX, width: f.height, height: f.width) : f
                }
                let initial = tiles.map(orient)
                let expected = [CGRect(x: 100, y: 100, width: 540, height: 800),
                                CGRect(x: 652, y: 100, width: 248, height: 394),
                                CGRect(x: 652, y: 506, width: 248, height: 394)].map(orient)
                for i in initial.indices {
                    let x = i == 0 ? tiles[i].maxX : tiles[i].minX
                    let p = orient(CGRect(x: x, y: tiles[i].midY, width: 0, height: 0)).origin
                    let pair = try XCTUnwrap(SharedDivider.find(at: p, windows: tilesInfo(initial),
                        screen: display, eventWindow: CGWindowID(i + 1)))
                    XCTAssertEqual(pair.stacked, stacked)
                    XCTAssertEqual(pair.members.count, 3)

                    let windows = initial.map(TestWindow.init)
                    let drag = SharedDividerDrag(pair: pair, readFrame: { windows[Int($0) - 1].frame },
                                                 lookup: { w, _ in windows[Int(w.id) - 1] })
                    windows[i].native.setFrame(expected[i], display: false)
                    drag.update(final: false)
                    XCTAssertEqual(windows.map(\.frame), expected)
                    windows[i].native.setFrame(initial[i], display: false)
                    drag.update(final: true)
                    XCTAssertEqual(windows.map(\.frame), initial)
                    XCTAssertEqual(windows[i].writes, 0)
                }
            }
        }
    }

    func testCompanionMinimumClampsWholeDividerOnRelease() throws {
        let pair = try XCTUnwrap(SharedDivider.find(at: CGPoint(x: 560, y: 300), windows: tilesInfo(tiles),
                                                    screen: display, eventWindow: 1))
        let windows = tiles.map(TestWindow.init)
        windows[2].floorWidth = 300
        let drag = SharedDividerDrag(pair: pair, readFrame: { windows[Int($0) - 1].frame },
                                     lookup: { w, _ in windows[Int(w.id) - 1] })
        windows[0].native.setFrame(CGRect(x: 100, y: 100, width: 560, height: 800), display: false)
        drag.update(final: false)
        XCTAssertEqual(windows[0].writes, 0)
        XCTAssertEqual(windows[1].frame.minX, 600)
        XCTAssertEqual(windows[2].frame.minX, 600)
        drag.update(final: true)
        XCTAssertEqual(windows[0].frame.maxX, 588)
        XCTAssertEqual(windows[0].writes, 1)
    }

    func testMissingOccludedOrInvalidCompanionPreventsWrites() throws {
        let p = CGPoint(x: 560, y: 300)
        let info = tilesInfo(tiles)
        let cover = window(4, CGRect(x: 577, y: 600, width: 200, height: 200))
        for list in [Array(info.prefix(2)), [cover] + info, Array(info.prefix(2)) + [window(3, tiles[2].offsetBy(dx: 40, dy: 0))]] {
            XCTAssertNil(SharedDivider.find(at: p, windows: list, screen: display, eventWindow: 1))
        }
        let pair = try XCTUnwrap(SharedDivider.find(at: p, windows: info, screen: display, eventWindow: 1))
        let windows = tiles.map(TestWindow.init)
        let drag = SharedDividerDrag(pair: pair, readFrame: { windows[Int($0) - 1].frame },
                                     lookup: { w, _ in w.id == 3 ? nil : windows[Int(w.id) - 1] })
        windows[0].native.setFrame(CGRect(x: 100, y: 100, width: 550, height: 800), display: false)
        drag.update(final: true)
        XCTAssertEqual(windows.map(\.writes), [0, 0, 0])
    }

    func testPreviewUsesAXFramesAndEndsOnceOnCancellation() {
        let a = TestWindow(left), b = TestWindow(right)
        let drag = makeSession(a, b)
        let displayed = expectation(description: "Preview on main queue")
        var previews = [[CGRect]]()
        drag.onFrames = { frames in
            XCTAssertTrue(Thread.isMainThread)
            previews.append(frames)
            if !frames.isEmpty { displayed.fulfill() }
        }
        b.native.setFrame(CGRect(x: -720, y: -70, width: 720, height: 1050), display: false)
        drag.update(final: false)
        wait(for: [displayed], timeout: 1)
        drag.cancel()
        drag.cancel()
        XCTAssertEqual(previews, [[a.frame, b.frame], []])
    }
}

extension SharedDividerTests {
    func testDockMotionIncludesInitialGenieStretch() {
        let initial = CGRect(x: 118, y: 112, width: 660, height: 428)
        XCTAssertFalse(GlassGroup.dockMotion(from: initial, to: initial))
        XCTAssertFalse(GlassGroup.dockMotion(from: initial, to: initial.offsetBy(dx: 10, dy: 12)))
        XCTAssertFalse(GlassGroup.dockMotion(from: initial, to: initial.insetBy(dx: 0.5, dy: 0)))
        XCTAssertTrue(GlassGroup.dockMotion(from: initial, to: CGRect(x: 118, y: 112, width: 663, height: 428)))
        XCTAssertTrue(GlassGroup.dockMotion(from: initial, to: initial.insetBy(dx: 0, dy: 2)))
    }

    /// Replay the two releases and both continuous drags in Video/Film.swift.
    /// Keep the third window visible even during the first approach.
    func testMovieSequence() throws {
        let area = CGRect(x: 0, y: 34, width: 1440, height: 790)
        let photo = CGRect(x: 118, y: 112, width: 660, height: 428)
        let notes = CGRect(x: 944, y: 176, width: 456, height: 321)
        let weather = CGRect(x: 1003, y: 645, width: 366, height: 184)
        var frames = [photo, notes, weather]
        func drop(_ index: Int, by offset: CGPoint) throws {
            frames[index] = frames[index].offsetBy(dx: offset.x, dy: offset.y)
            let items = tilesInfo(frames)
            let moving = items[index]
            let pointer = CGPoint(x: moving.frame.minX + 144, y: moving.frame.minY + 22)
            let plan = try XCTUnwrap(GlassJoin.nearest(moving: moving, windows: items,
                                                        screen: area, pointer: pointer))
            XCTAssertTrue(plan.connected)
            XCTAssertEqual(plan.vertical, index == 2)
            let preview = GlassSurface(frames: plan.members.map(\.frame), vertical: plan.vertical)
            let seam = index == 1 ? CGPoint(x: 806, y: 320) : CGPoint(x: 1019, y: 567)
            XCTAssertTrue(preview.material.contains(seam))
            let targets = try XCTUnwrap(plan.destinations())
            for (member, target) in zip(plan.members, targets) { frames[Int(member.id)-1] = target }
            XCTAssertTrue(GlassGroup.intact(targets))
        }
        try drop(1, by: CGPoint(x: -110, y: -16))
        XCTAssertEqual(frames, [photo, CGRect(x: 790, y: 112, width: 456, height: 428), weather])
        try drop(2, by: CGPoint(x: -167, y: -50))
        let windows = frames.map(TestWindow.init)
        func resize(_ point: CGPoint, shifts: [CGFloat], members: Int) throws {
            let split = try XCTUnwrap(SharedDivider.handle(at: point, windows: tilesInfo(windows.map(\.frame)),
                                                           screen: area))
            XCTAssertEqual(split.members.count, members)
            let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0)-1].frame },
                                         lookup: { w, _ in windows[Int(w.id)-1] })
            for (i, shift) in shifts.enumerated() {
                drag.update(final: i == shifts.count - 1, shift: shift)
                XCTAssertTrue(GlassGroup.intact(windows.map(\.frame)))
                if members == 3 {
                    XCTAssertEqual(windows[0].frame.width, 660 + shift)
                    XCTAssertEqual(windows[2].frame.width, 456 - shift)
                } else {
                    XCTAssertEqual(windows[1].frame.height, 306 + shift)
                    XCTAssertEqual(windows[2].frame.height, 306 - shift)
                }
            }
        }
        try resize(CGPoint(x: 784, y: 339), shifts: [119, -99, 49], members: 3)
        try resize(CGPoint(x: 1067, y: 424), shifts: [66, -28], members: 2)
        XCTAssertEqual(windows.map(\.frame), [
            CGRect(x: 118, y: 112, width: 709, height: 624),
            CGRect(x: 839, y: 112, width: 407, height: 278),
            CGRect(x: 839, y: 402, width: 407, height: 334)
        ])
    }

    func testGrabInEmptyGapAndTIntersectionMovesWholeGroup() throws {
        for stacked in [false, true] {
            let initial = tiles.map { GlassJoin.axis($0, stacked) }
            for y: CGFloat in [215, 498, 500, 505, 760] {
                let point = stacked ? CGPoint(x: y, y: 566) : CGPoint(x: 566, y: y)
                let split = try XCTUnwrap(SharedDivider.handle(at: point, windows: tilesInfo(initial), screen: display))
                XCTAssertEqual(split.members.count, 3)
                XCTAssertEqual(split.stacked, stacked)
                let windows = initial.map(TestWindow.init)
                let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0) - 1].frame },
                                              lookup: { w, _ in windows[Int(w.id) - 1] })
                for shift: CGFloat in [80, -90, 30, 0] {
                    drag.update(final: shift == 0, shift: shift)
                    let frames = windows.map { GlassJoin.axis($0.frame, stacked) }
                    XCTAssertEqual(frames[0].maxX, 560 + shift)
                    XCTAssertEqual(frames[1].minX, 572 + shift)
                    XCTAssertEqual(frames[2].minX, 572 + shift)
                    XCTAssertTrue(GlassGroup.intact(frames))
                }
            }
        }
    }

    func testHandleInsideColumnOnlyRedistributesThatColumn() throws {
        let split = try XCTUnwrap(SharedDivider.handle(at: CGPoint(x: 740, y: 500),
                                                       windows: tilesInfo(tiles), screen: display))
        XCTAssertTrue(split.stacked)
        XCTAssertEqual(split.members.count, 2)
        let windows = tiles.map(TestWindow.init)
        let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0) - 1].frame },
                                      lookup: { w, _ in windows[Int(w.id) - 1] })
        drag.update(final: true, shift: -60)
        XCTAssertEqual(windows[0].frame, tiles[0])
        XCTAssertEqual(windows[1].frame.maxY, 434)
        XCTAssertEqual(windows[2].frame.minY, 446)
        XCTAssertEqual(windows[2].frame.maxY, 900)
    }

    func testHandleRespectsUnknownMinimumAndForegroundWindows() throws {
        let p = CGPoint(x: 566, y: 240)
        let list = tilesInfo(tiles)
        let cover = window(4, CGRect(x: 561, y: 100, width: 10, height: 300))
        XCTAssertNil(SharedDivider.handle(at: p, windows: [cover] + list, screen: display))
        XCTAssertNil(SharedDivider.handle(at: CGPoint(x: 540, y: 240), windows: list, screen: display))
        let split = try XCTUnwrap(SharedDivider.handle(at: p, windows: list, screen: display))
        let windows = tiles.map(TestWindow.init)
        windows[2].floorWidth = 311
        let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0) - 1].frame },
                                      lookup: { w, _ in windows[Int(w.id) - 1] })
        drag.update(final: true, shift: 125)
        XCTAssertEqual(windows[0].frame.maxX, 577)
        XCTAssertEqual(windows[1].frame.minX, 589)
        XCTAssertEqual(windows[2].frame.minX, 589)
        XCTAssertTrue(GlassGroup.intact(windows.map(\.frame)))
    }

    func testFlushHandleAndUnresolvableMember() throws {
        let split = try XCTUnwrap(SharedDivider.handle(at: seam,
            windows: [window(1,left),window(2,right)], screen: screen))
        let a = TestWindow(left)
        let drag = SharedDividerDrag(pair: split, readFrame: { _ in nil },
                                      lookup: { w, _ in w.id == 1 ? a : nil })
        drag.update(final: true, shift: 120)
        XCTAssertEqual(a.writes, 0)
    }
}

extension SharedDividerTests {
    func testTerminalRowsNeverBecomeAPermanentMinimum() throws {
        let split = try XCTUnwrap(SharedDivider.handle(at: CGPoint(x: 740, y: 500),
                                                       windows: tilesInfo(tiles), screen: display))
        let windows = tiles.map(TestWindow.init)
        windows[2].step = 15
        let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0)-1].frame },
                                     lookup: { w, _ in windows[Int(w.id)-1] })
        for shift in [1, 4, 9, 41, 150, 174, 79, -33, 124] {
            drag.update(final: false, shift: CGFloat(shift))
            XCTAssertEqual(windows[1].frame.height, tiles[1].height + CGFloat(shift))
            XCTAssertLessThan(windows[1].frame.maxY, windows[2].frame.minY)
            XCTAssertEqual(windows[2].frame.maxY, tiles[2].maxY)
        }
        drag.update(final: true, shift: 124)
        XCTAssertEqual(windows[1].frame.height, tiles[1].height + 120)
        XCTAssertEqual(windows[2].frame.height, tiles[2].height - 120)
        XCTAssertEqual(windows[0].frame, tiles[0])
        XCTAssertTrue(GlassGroup.intact(windows.map(\.frame)))
    }

    func testTerminalColumnsStayAlignedOnReleaseWithThreeWindows() throws {
        let split = try XCTUnwrap(SharedDivider.handle(at: CGPoint(x: 566, y: 240),
                                                       windows: tilesInfo(tiles), screen: display))
        let windows = tiles.map(TestWindow.init)
        windows[2].step = 7
        let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0)-1].frame },
                                     lookup: { w, _ in windows[Int(w.id)-1] })
        for shift: CGFloat in [1, 8, 55, -23, 139] {
            drag.update(final: false, shift: shift)
            XCTAssertEqual(windows[0].frame.width, tiles[0].width + shift)
        }
        drag.update(final: true, shift: 139)
        XCTAssertEqual(windows[0].frame.width, tiles[0].width + 140)
        XCTAssertEqual(windows[1].frame.minX, windows[2].frame.minX)
        XCTAssertTrue(GlassGroup.intact(windows.map(\.frame)))
    }
}

extension SharedDividerTests {
    func testRowRoundingDoesNotReverseSlowBrowserResize() throws {
        let split = try XCTUnwrap(SharedDivider.handle(at: CGPoint(x: 740, y: 500),
                                                       windows: tilesInfo(tiles), screen: display))
        let windows = tiles.map(TestWindow.init)
        windows[2].step = 15
        windows[2].rounding = .up
        let drag = SharedDividerDrag(pair: split, readFrame: { windows[Int($0)-1].frame },
                                     lookup: { w, _ in windows[Int(w.id)-1] })
        var previous = tiles[1].height
        for shift in 1...150 {
            drag.update(final: false, shift: CGFloat(shift))
            XCTAssertGreaterThanOrEqual(windows[1].frame.height, previous)
            XCTAssertEqual(windows[1].frame.height, tiles[1].height + CGFloat(shift), accuracy: 8)
            previous = windows[1].frame.height
            XCTAssertLessThan(windows[1].frame.maxY, windows[2].frame.minY)
        }
        XCTAssertLessThan(windows[2].writes, 35)
        drag.update(final: true, shift: 149)
        XCTAssertEqual(windows[2].frame.height, tiles[2].height - 150)
        XCTAssertTrue(GlassGroup.intact(windows.map(\.frame)))
    }
}
