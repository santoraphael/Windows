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
