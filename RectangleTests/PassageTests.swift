import XCTest
@testable import Rectangle

final class PassageTests: XCTestCase {
    private func display(_ id: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Monitor {
        let rect = CGRect(x: x, y: y, width: w, height: h)
        return Monitor(id: id, name: id, bounds: rect, area: rect.insetBy(dx: 0, dy: 30))
    }
    private var setup: Topology {
        Topology(screens: [display("Mac", 0, 0, 1512, 982), display("HDMI", -1920, -908, 1920, 1080),
                           display("Wide", 0, -1440, 3440, 1440)])
    }

    func testThreeDisplaysOnlyCatchBlockedPortions() throws {
        let routes = EdgePassage.routes(setup)
        XCTAssertEqual(routes.count, 3)
        XCTAssertFalse(routes.contains { $0.source.id == "HDMI" })
        let down = try XCTUnwrap(routes.first { $0.side == .bottom })
        XCTAssertEqual(down.blocked, 1512 ... 3440)
        XCTAssertFalse(down.matches(CGPoint(x: 1511, y: -1)))
        XCTAssertFalse(down.matches(CGPoint(x: 2000, y: -5)))
        let p = CGPoint(x: 2580, y: -1)
        XCTAssertTrue(down.matches(p))
        XCTAssertEqual(down.landing(from: p, dragging: false), CGPoint(x: 1134, y: 6))
        XCTAssertEqual(down.landing(from: p, dragging: true), CGPoint(x: 1134, y: 40))
        let left = try XCTUnwrap(routes.first { $0.side == .left && $0.source.id == "Wide" })
        XCTAssertEqual(left.blocked, -1440 ... -908)
        XCTAssertFalse(left.matches(CGPoint(x: 0, y: -908)))
        XCTAssertEqual(left.landing(from: CGPoint(x: 0, y: -1200), dragging: false), CGPoint(x: -6, y: -728))
        let mac = try XCTUnwrap(routes.first { $0.source.id == "Mac" })
        XCTAssertEqual(mac.blocked, 172 ... 982)
        XCTAssertEqual(mac.target.id, "HDMI")
    }

    func testGapBetweenNeighborsAndManualDestination() throws {
        let layout = Topology(screens: [display("A", -1000, 0, 1000, 800), display("B", 0, 0, 600, 300),
                                        display("C", 0, 500, 600, 300)])
        let routes = EdgePassage.routes(layout)
        XCTAssertEqual(routes.map(\.blocked), [300 ... 400, 400 ... 500])
        XCTAssertEqual(routes.map(\.target.id), ["B", "C"])
        var r = try XCTUnwrap(routes.first)
        r.rule = PassageRule(target: "C", start: 0.25, end: 0.75, entry: 0.2, exit: 0.6)
        XCTAssertFalse(r.matches(CGPoint(x: -1, y: 324)))
        XCTAssertTrue(r.matches(CGPoint(x: -1, y: 350)))
        XCTAssertFalse(r.matches(CGPoint(x: -1, y: 375)))
        XCTAssertEqual(r.landing(from: CGPoint(x: -1, y: 350), dragging: false), CGPoint(x: 6, y: 620))
    }

    func testTopEdgeAndCornerInset() throws {
        let layout = Topology(screens: [display("A", 0, 0, 1500, 900), display("B", 250, -600, 1000, 600)])
        let routes = EdgePassage.routes(layout)
        XCTAssertEqual(routes.count, 2)
        let r = try XCTUnwrap(routes.first)
        XCTAssertEqual(r.side, .top)
        XCTAssertEqual(r.landing(from: .zero, dragging: true), CGPoint(x: 290, y: -40))
    }

    func testAlignedSingleAndAmbiguousDisplaysAreIgnored() {
        let a = display("A", 0, 0, 600, 300)
        XCTAssertTrue(EdgePassage.routes(Topology(screens: [a])).isEmpty)
        XCTAssertTrue(EdgePassage.routes(Topology(screens: [a, display("B", 600, 0, 1200, 300)])).isEmpty)
        var ambiguous = setup
        ambiguous.screens[0].ambiguous = true
        XCTAssertTrue(EdgePassage.routes(ambiguous).isEmpty)
    }

    func testRequiresContinuedOutwardMotionWithinOneGesture() {
        let routes = EdgePassage.routes(setup)
        var state = PassagePressure()
        func push(_ t: Double, _ dy: CGFloat, _ dx: CGFloat = 0, drag: Bool = false) -> Bool {
            state.push(CGPoint(x: 2580, y: -1), delta: CGPoint(x: dx, y: dy), time: t,
                       dragging: drag, routes: routes) != nil
        }
        XCTAssertFalse(push(1, 200))
        XCTAssertFalse(push(1.03, 12, 40))
        XCTAssertFalse(push(1.04, 20))
        XCTAssertFalse(push(1.05, -20))
        XCTAssertFalse(push(1.06, 20))
        XCTAssertFalse(push(1.35, 20))
        XCTAssertFalse(push(1.36, 20, drag: true))
        XCTAssertFalse(push(1.37, 5, drag: true))
        XCTAssertTrue(push(1.38, 5, drag: true))
        XCTAssertFalse(push(1.39, 30))
        XCTAssertFalse(push(1.4, 30))
        XCTAssertFalse(push(1.7, 30))
        XCTAssertTrue(push(1.72, 30))
    }

    func testRulesPersistPerHardwareSetAndCanBeReset() throws {
        let suite = "PassageTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = PassageController(defaults: defaults)
        first.configure(setup)
        let route = try XCTUnwrap(first.routes.first { $0.side == .bottom })
        first.enabled = true
        let rule = PassageRule(enabled: false, start: 0.1, end: 0.8, entry: 0.2, exit: 0.9)
        first.save(rule, for: route.id)
        let second = PassageController(defaults: defaults)
        XCTAssertTrue(second.enabled)
        second.configure(Topology(screens: setup.screens.reversed()))
        func current() throws -> EdgePassage { try XCTUnwrap(second.routes.first { $0.id == route.id }) }
        XCTAssertEqual(try current().rule, rule)
        XCTAssertFalse(try current().matches(CGPoint(x: 2580, y: -1)))
        second.configure(Topology(screens: setup.screens.filter { $0.id != "HDMI" }))
        XCTAssertEqual(try current().rule, route.automatic)
        second.configure(setup)
        second.save(PassageRule(start: 1), for: route.id)
        XCTAssertEqual(try current().rule, rule)
        second.save(nil, for: route.id)
        XCTAssertEqual(try current().rule, route.automatic)
    }
}

extension PassageTests {
    private func desk(_ corrections: [String: DisplayCalibration] = [:]) -> [PhysicalDisplay] {
        PhysicalDisplay.layout(setup, sizes: [
            "Wide": CGSize(width: 800, height: 340), "HDMI": CGSize(width: 680, height: 380),
            "Mac": CGSize(width: 300, height: 195)
        ], adjustments: corrections)
    }

    private func cross(_ start: CGPoint, _ end: CGPoint, delta: CGPoint,
                       displays: [PhysicalDisplay], drag: Bool = false, delay: TimeInterval = 0.01) -> CGPoint? {
        var tracking = DisplayContinuity()
        let routes = EdgePassage.routes(setup)
        XCTAssertNil(tracking.crossing(start, delta: .zero, time: 1, dragging: drag, displays: displays, routes: routes))
        return tracking.crossing(end, delta: delta, time: 1 + delay, dragging: drag, displays: displays, routes: routes)
    }

    func testPhysicalCenterBothDirectionsAndNativeOvershoot() {
        let displays = desk()
        XCTAssertEqual(displays.first { $0.id == "Mac" }?.frame.origin, CGPoint(x: 250, y: 340))
        XCTAssertEqual(displays.first { $0.id == "HDMI" }?.frame.origin, CGPoint(x: -680, y: -20))
        XCTAssertEqual(cross(CGPoint(x: 10, y: -720), CGPoint(x: -12, y: -720), delta: CGPoint(x: -22, y: 0),
                             displays: displays), CGPoint(x: -12, y: -368))
        XCTAssertEqual(cross(CGPoint(x: -10, y: -368), CGPoint(x: 8, y: -368), delta: CGPoint(x: 18, y: 0),
                             displays: displays), CGPoint(x: 8, y: -720))
    }

    func testPhysicalColumnDuringDragAndReturn() {
        let displays = desk()
        XCTAssertEqual(cross(CGPoint(x: 1720, y: -1), CGPoint(x: 1720, y: -1), delta: CGPoint(x: 0, y: 7),
                             displays: displays, drag: true), CGPoint(x: 756, y: 7))
        XCTAssertEqual(cross(CGPoint(x: 756, y: 10), CGPoint(x: 756, y: -5), delta: CGPoint(x: 0, y: -15),
                             displays: displays, drag: true), CGPoint(x: 1720, y: -5))
        XCTAssertNil(cross(CGPoint(x: 3000, y: -1), CGPoint(x: 3000, y: -1), delta: CGPoint(x: 0, y: 7),
                           displays: displays))
    }

    func testUsesMillimetersAwayFromCenterAndWithOffset() throws {
        let displays = desk(["HDMI": DisplayCalibration(y: 20)])
        let p = try XCTUnwrap(cross(CGPoint(x: 0, y: -1080), CGPoint(x: 0, y: -1080),
                                    delta: CGPoint(x: -8, y: 0), displays: displays))
        XCTAssertEqual(p.y, -908 + 1080 * 85.0 / 380, accuracy: 0.001)
        XCTAssertEqual(p.x, -8)
        let q = try XCTUnwrap(cross(p, CGPoint(x: 9, y: p.y), delta: CGPoint(x: 17, y: 0), displays: displays))
        XCTAssertEqual(q.y, -1080, accuracy: 0.001)
    }

    func testContinuityIgnoresStaleWarpsAndFirstContact() {
        let displays = desk()
        XCTAssertNil(cross(CGPoint(x: 10, y: -720), CGPoint(x: -12, y: -720), delta: CGPoint(x: -22, y: 0),
                           displays: displays, delay: 1))
        XCTAssertNil(cross(CGPoint(x: 10, y: -720), CGPoint(x: -12, y: -720), delta: .zero, displays: displays))
        XCTAssertNil(cross(CGPoint(x: 10, y: -1200), CGPoint(x: 0, y: -1200), delta: CGPoint(x: -10, y: 0),
                           displays: displays))
        XCTAssertTrue(PhysicalDisplay.layout(setup, sizes: [:], adjustments: [:]).isEmpty)
    }
}

extension PassageTests {
    func testCalibrationIsIndependentOfEdgeRulesAndDisplayOrder() throws {
        let name = "PassageTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let sizes = Dictionary(uniqueKeysWithValues: desk().map { ($0.id, $0.size) })
        let a = PassageController(defaults: defaults)
        a.configure(setup, measurements: sizes)
        let rule = try XCTUnwrap(a.routes.first)
        let custom = PassageRule(enabled: false, entry: 0.15, exit: 0.7)
        a.save(custom, for: rule.id)
        a.continuous = true
        let correction = DisplayCalibration(x: -15, y: 8, scale: 0.9)
        a.calibrate(correction, for: "HDMI")
        let b = PassageController(defaults: defaults)
        b.configure(Topology(screens: setup.screens.reversed()), measurements: sizes)
        XCTAssertTrue(b.continuous)
        XCTAssertEqual(b.displays.first { $0.id == "HDMI" }?.calibration, correction)
        XCTAssertEqual(b.routes.first { $0.id == rule.id }?.rule, custom)
        b.configure(Topology(screens: setup.screens.filter { $0.id != "Mac" }), measurements: sizes)
        XCTAssertEqual(b.displays.first { $0.id == "HDMI" }?.calibration, DisplayCalibration())
    }
}

extension PassageTests {
    private func sample(_ x: CGFloat, _ y: CGFloat, dx: Int64, dy: Int64 = 0, ms: UInt64,
                        drag: Bool = false, flags: CGEventFlags = []) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: drag ? .leftMouseDragged : .mouseMoved,
                                          mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left))
        event.timestamp = ms * 1_000_000
        event.flags = flags
        event.setIntegerValueField(.mouseEventDeltaX, value: dx)
        event.setIntegerValueField(.mouseEventDeltaY, value: dy)
        return event
    }

    func testTapPreservesFastReversalsAndMotionWhileDockIsBusy() throws {
        let probe = expectation(description: "Background Dock query started")
        let resume = DispatchSemaphore(value: 0)
        defer { resume.signal() }
        let motion = PassageMotion(checkMissionControl: {
            probe.fulfill()
            _ = resume.wait(timeout: .now() + 2)
            return false
        })
        motion.configure(routes: EdgePassage.routes(setup), displays: desk())
        motion.setAllowed(true)
        motion.transform(.mouseMoved, try sample(10, -720, dx: -6, ms: 1000))
        wait(for: [probe], timeout: 1)
        for i in 1 ... 100 {
            let left = i % 2 == 1
            let dx: Int64 = left ? -20 : 20
            let time = UInt64(1000 + i)
            let event = try sample(left ? -10 : 10, left ? -720 : -368, dx: dx, ms: time)
            motion.transform(.mouseMoved, event)
            XCTAssertEqual(event.location, CGPoint(x: left ? -10 : 10, y: left ? -368 : -720))
            XCTAssertEqual(event.timestamp, time * 1_000_000)
            XCTAssertEqual(event.getIntegerValueField(.mouseEventDeltaX), dx)
        }
    }

    func testTapBypassPauseAndDrag() throws {
        let motion = PassageMotion(checkMissionControl: { false })
        motion.configure(routes: EdgePassage.routes(setup), displays: desk())
        motion.setAllowed(true)
        motion.transform(.mouseMoved, try sample(8, -720, dx: -10, ms: 100))
        let option = try sample(-10, -720, dx: -18, ms: 102, flags: .maskAlternate)
        motion.transform(.mouseMoved, option)
        XCTAssertEqual(option.location, CGPoint(x: -10, y: -720))
        motion.setAllowed(false)
        motion.transform(.mouseMoved, try sample(8, -720, dx: 18, ms: 104))
        let paused = try sample(-10, -720, dx: -18, ms: 106)
        motion.transform(.mouseMoved, paused)
        XCTAssertEqual(paused.location, CGPoint(x: -10, y: -720))
        motion.setAllowed(true)
        motion.transform(.leftMouseDragged, try sample(1720, -1, dx: 0, dy: 12, ms: 108, drag: true))
        let drag = try sample(1720, -1, dx: 0, dy: 2, ms: 110, drag: true)
        motion.transform(.leftMouseDragged, drag)
        XCTAssertEqual(drag.type, .leftMouseDragged)
        XCTAssertEqual(drag.location, CGPoint(x: 756, y: 2))
    }

    func testContinuousFallbackNeedsOnlyOneExtraPointAndNoCooldown() {
        var pressure = PassagePressure()
        let routes = EdgePassage.routes(setup)
        for i in 1 ... 4 {
            let crossing = pressure.push(CGPoint(x: 3000, y: -1), delta: CGPoint(x: 0, y: 1),
                                         time: Double(i) / 1000, dragging: false, routes: routes, continuous: true)
            XCTAssertEqual(crossing != nil, i.isMultiple(of: 2))
        }
    }
}

extension PassageTests {
    func testAlignExternalDisplaysAtBaseAndHitSameHeight() throws {
        var topology = setup
        topology.screens[0].builtIn = true
        let sizes = Dictionary(uniqueKeysWithValues: desk().map { ($0.id, $0.size) })
        let screens = PhysicalDisplay.layout(topology, sizes: sizes, adjustments: [:])
        let pair = try XCTUnwrap(DisplayAlignment.pairs(screens).first)
        XCTAssertEqual(pair.reference.id, "Wide")
        XCTAssertEqual(pair.moving.id, "HDMI")
        XCTAssertEqual(pair.alignment(0).y, 20)
        XCTAssertEqual(pair.alignment(0.5).y, 0)
        XCTAssertEqual(pair.alignment(1).y, -20)
        XCTAssertEqual(pair.reversed.alignment(1).y, 20)
        let aligned = desk(["HDMI": pair.alignment(1)])
        let point = try XCTUnwrap(cross(CGPoint(x: 6, y: -2), CGPoint(x: -5, y: -2),
                                        delta: CGPoint(x: -11, y: 0), displays: aligned))
        XCTAssertEqual(point.y, 172 - (2 * 340.0 / 1440) * (1080.0 / 380), accuracy: 0.01)
    }

    func testLineIsClippedToEachDisplayAndTracksPhysicalPosition() throws {
        let screens = desk(["HDMI": DisplayCalibration(x: 0, y: -15, scale: 1.05)])
        for pair in DisplayAlignment.pairs(screens) where pair.guide(at: 0.5) != nil {
            for fraction in [CGFloat(0), 0.25, 0.5, 0.85, 1] {
                let frames = pair.strips(at: fraction)
                XCTAssertEqual(frames.count, 2)
                let mm = try XCTUnwrap(pair.guide(at: fraction))
                for (screen, frame) in zip([pair.reference, pair.moving], frames) {
                    XCTAssertTrue(screen.screen.bounds.contains(frame))
                    let center = CGPoint(x: frame.midX, y: frame.midY)
                    XCTAssertEqual(screen.millimeters(pair.side, at: center), mm, accuracy: 0.25)
                }
            }
        }
    }

    func testVerticalPairAlignsHorizontallyAndCanRecoverLostOverlap() throws {
        let screens = desk(["Mac": DisplayCalibration(x: 900, y: 8)])
        let pair = try XCTUnwrap(DisplayAlignment.pairs(screens).first { $0.side == .bottom })
        XCTAssertTrue(pair.strips(at: 0.5).isEmpty)
        XCTAssertEqual(pair.alignment(0), DisplayCalibration(x: -250, y: 8))
        XCTAssertEqual(pair.alignment(0.5), DisplayCalibration(x: 0, y: 8))
        XCTAssertEqual(pair.alignment(1), DisplayCalibration(x: 250, y: 8))
        let updated = desk(["Mac": pair.alignment(1)])
        let restored = try XCTUnwrap(DisplayAlignment.pairs(updated).first { $0.side == .bottom })
        XCTAssertEqual(restored.strips(at: 0.6).count, 2)
        XCTAssertTrue(restored.strips(at: 0.6).allSatisfy { $0.width == 5 })
        XCTAssertTrue(DisplayAlignment.pairs([screens[0]]).isEmpty)
    }
}

extension PassageTests {
    private func threeDisplays(_ offset: CGFloat = -400, _ height: CGFloat = -20) throws -> ThreeDisplayDesk {
        var t = setup
        t.screens[0].builtIn = true
        let sizes = Dictionary(uniqueKeysWithValues: desk().map { ($0.id, $0.size) })
        let screens = PhysicalDisplay.layout(t, sizes: sizes, adjustments: [
            "Mac": DisplayCalibration(x: offset), "HDMI": DisplayCalibration(y: height)])
        return try XCTUnwrap(ThreeDisplayDesk(screens))
    }

    func testBothHalvesOfLaptopReturnThroughTheSameUpperDisplay() throws {
        for drag in [false, true] {
            let d = try threeDisplays()
            let m = PassageMotion(checkMissionControl: { false })
            m.configure(routes: EdgePassage.routes(setup), displays: [d.left, d.right, d.laptop])
            m.setAllowed(true)
            for x: CGFloat in [378, 1134] {
                let start = try sample(x, 10, dx: 0, dy: -5, ms: 100, drag: drag)
                m.transform(start.type, start)
                let up = try sample(x, -10, dx: 0, dy: -20, ms: 110, drag: drag)
                m.transform(up.type, up)
                let top = x < 756 ? d.left : d.right
                XCTAssertTrue(top.screen.bounds.contains(up.location))
                let edge = top.screen.bounds.maxY - 1
                let wall = try sample(up.location.x, edge, dx: 0, dy: 9, ms: 120, drag: drag)
                m.transform(wall.type, wall)
                let back = try sample(up.location.x, edge, dx: 0, dy: 7, ms: 130, drag: drag)
                m.transform(back.type, back)
                XCTAssertEqual(back.location.x, x, accuracy: 0.01)
                XCTAssertEqual(back.location.y, 7, accuracy: 0.01)
            }
        }
    }

    func testGuidesMoveInRequestedDirectionAndSetSplit() throws {
        let d = try threeDisplays()
        let horizontal = d.calibration(forLaptop: true, fraction: 0.7)
        let vertical = d.calibration(forLaptop: false, fraction: 0.65)
        let adjusted = try threeDisplays(horizontal.x, vertical.y)
        XCTAssertEqual(adjusted.split, 0.7, accuracy: 0.001)
        XCTAssertEqual(adjusted.leftFraction, 0.65, accuracy: 0.001)
        XCTAssertEqual(adjusted.lines(forLaptop: false)[0], d.lines(forLaptop: false)[0])
        XCTAssertGreaterThan(adjusted.lines(forLaptop: false)[1].minY, d.lines(forLaptop: false)[1].minY)
        XCTAssertGreaterThan(adjusted.lines(forLaptop: true)[2].minX, d.lines(forLaptop: true)[2].minX)
        XCTAssertEqual(adjusted.lines(forLaptop: true)[2].midX, 1512 * 0.7, accuracy: 1)
        XCTAssertEqual(adjusted.target(from: d.laptop, side: .top, mm: -10)?.id, "HDMI")
        XCTAssertEqual(adjusted.target(from: d.laptop, side: .top, mm: 10)?.id, "Wide")
    }

    func testCrossingFollowsVisibleGuidesAfterPauseAndWithRoundedDelta() throws {
        var t = setup
        t.screens[0].builtIn = true
        t.screens[1] = display("HDMI", -1524, -1080, 1920, 1080)
        t.screens[2] = display("Wide", 396, -1440, 3440, 1440)
        let screens = PhysicalDisplay.layout(t, sizes: [
            "Wide": CGSize(width: 801.6, height: 338.667), "HDMI": CGSize(width: 677.33, height: 381),
            "Mac": CGSize(width: 301, height: 195)
        ], adjustments: ["Wide": DisplayCalibration(x: -7, y: -2),
                         "HDMI": DisplayCalibration(y: -34.009, scale: 1.04589),
                         "Mac": DisplayCalibration(x: -332.59)])
        let d = try XCTUnwrap(ThreeDisplayDesk(screens))
        let guides = d.lines(forLaptop: false)
        let blue = d.right.screen.bounds.midY
        let yellow = guides[1].midY
        XCTAssertEqual(blue, guides[0].midY, accuracy: 0.5)
        XCTAssertEqual(yellow + 1080, 627, accuracy: 1)
        let seam = d.right.screen.bounds.minX
        for drag in [true, false] {
            for (distance, delta, delay) in [(0.5, Int64(0), UInt64(6)), (1, 2, 350), (4, 8, 1800)] {
                let motion = PassageMotion(checkMissionControl: { false })
                motion.configure(routes: EdgePassage.routes(t), displays: screens)
                motion.setAllowed(true)
                let start = try sample(seam + distance, blue, dx: -1, ms: 100, drag: drag)
                motion.transform(start.type, start)
                let left = try sample(seam - distance, blue, dx: -delta, ms: 100 + delay, drag: drag)
                motion.transform(left.type, left)
                XCTAssertEqual(left.location.y, yellow, accuracy: 0.5)
                let back = try sample(seam + distance, left.location.y, dx: delta, ms: 100 + 2 * delay, drag: drag)
                motion.transform(back.type, back)
                XCTAssertEqual(back.location.y, blue, accuracy: 0.01)
            }
        }
    }

    func testQueuedMotionDoesNotUndoAlignmentOrApplyItTwice() throws {
        for drag in [true, false] {
            let m = PassageMotion(checkMissionControl: { false })
            m.configure(routes: EdgePassage.routes(setup), displays: desk())
            m.setAllowed(true)
            func move(_ x: CGFloat, _ y: CGFloat, _ dx: Int64, _ dy: Int64, _ ms: UInt64) throws -> CGPoint {
                let event = try sample(x, y, dx: dx, dy: dy, ms: ms, drag: drag)
                m.transform(event.type, event)
                return event.location
            }
            _ = try move(4, -720, -1, 0, 100)
            XCTAssertEqual(try move(-4, -720, -8, 0, 106), CGPoint(x: -4, y: -368))
            XCTAssertEqual(try move(-7, -719, -3, 1, 109), CGPoint(x: -7, y: -367))
            XCTAssertEqual(try move(-9, -718, -2, 1, 113), CGPoint(x: -9, y: -366))
            XCTAssertEqual(try move(-12, -365, -3, 1, 116), CGPoint(x: -12, y: -365))
            XCTAssertEqual(try move(-14, -717, -2, 0, 119), CGPoint(x: -14, y: -717))
        }
    }

    func testPhysicalCursorKeepsNewHeightBeyondQueuedEvents() throws {
        for drag in [false, true] {
            var hardware = CGPoint(x: 2, y: -720)
            var moves = [CGPoint]()
            let motion = PassageMotion(moveCursor: { point in
                hardware = point
                moves.append(point)
                return .success
            }, checkMissionControl: { false })
            motion.configure(routes: EdgePassage.routes(setup), displays: desk())
            motion.setAllowed(true)
            func step(_ dx: Int64, _ ms: UInt64) throws -> CGPoint {
                hardware.x += CGFloat(dx)
                let event = try sample(hardware.x, hardware.y, dx: dx, ms: ms, drag: drag)
                motion.transform(event.type, event)
                XCTAssertEqual(event.location, hardware)
                XCTAssertEqual(event.getIntegerValueField(.mouseEventDeltaX), dx)
                return event.location
            }
            _ = try step(0, 100)
            XCTAssertEqual(try step(-4, 105).y, -368)
            XCTAssertEqual(try step(-4, 165).y, -368)
            XCTAssertEqual(try step(8, 183).y, -720)
            XCTAssertEqual(try step(5, 250).y, -720)
            XCTAssertEqual(moves, [CGPoint(x: -2, y: -368), CGPoint(x: 2, y: -720)])
        }
    }

    func testRejectedCursorMoveLeavesNativeEventAndNoQueuedTranslation() throws {
        var attempts = 0
        let motion = PassageMotion(moveCursor: { _ in attempts += 1; return .failure },
                                   checkMissionControl: { false })
        motion.configure(routes: EdgePassage.routes(setup), displays: desk())
        motion.setAllowed(true)
        for i in 0...2 {
            let e = try sample(CGFloat(1 - 2 * i), -720, dx: -2, ms: UInt64(100 + 5 * i))
            motion.transform(.mouseMoved, e)
            XCTAssertEqual(e.location.y, -720)
        }
        XCTAssertEqual(attempts, 1)
    }

    func testCursorResumesPhysicalInputImmediatelyAfterSuccessfulWarpOnly() {
        var operations: [String] = []
        var result = CGError.success
        let cursor = PassageCursor(warp: { _ in operations.append("warp"); return result },
                                   resume: { operations.append("resume"); return .failure })
        XCTAssertEqual(cursor.move(to: CGPoint(x: 25, y: -720)), .success)
        result = .failure
        XCTAssertEqual(cursor.move(to: CGPoint(x: -25, y: -368)), .failure)
        XCTAssertEqual(operations, ["warp", "resume", "warp"])
    }

    func testHardwareDeltaIncludingTheWarpNeverMovesCursorTwice() throws {
        for drag in [false, true] {
            for rightToLeft in [true, false] {
                var warps = 0
                let m = PassageMotion(moveCursor: { _ in warps += 1; return .success },
                                      checkMissionControl: { false })
                m.configure(routes: EdgePassage.routes(setup), displays: desk())
                m.setAllowed(true)
                let sign: CGFloat = rightToLeft ? -1 : 1
                let rawY: CGFloat = rightToLeft ? -720 : -368
                let correctedY: CGFloat = rightToLeft ? -368 : -720
                _ = m.destination(drag ? .leftMouseDragged : .mouseMoved,
                                  try sample(-sign * 5, rawY, dx: Int64(sign), ms: 100, drag: drag))
                let cross = try sample(sign * 2, rawY, dx: Int64(sign * 7), ms: 108, drag: drag)
                m.transform(cross.type, cross)
                XCTAssertEqual(cross.location.y, correctedY)
                for i in 1...6 {
                    let x = sign * CGFloat(2 + 4 * i)
                    let y = correctedY + CGFloat(i)
                    let dy: Int64 = i == 1 ? Int64(correctedY - rawY + 1) : 1
                    let e = try sample(x, y, dx: Int64(sign * 4), dy: dy, ms: UInt64(108 + 8 * i), drag: drag)
                    m.transform(e.type, e)
                    XCTAssertEqual(e.location, CGPoint(x: x, y: y))
                }
                XCTAssertEqual(warps, 1)
            }
        }
    }

    func testMenuBarCorrectionIsOneMoveWithoutPhysicalDeltaOrFeedback() throws {
        let delivered = expectation(description: "One cursor origin update")
        let pointer = PassagePointer { event in
            XCTAssertEqual(event.type, .mouseMoved)
            XCTAssertEqual(event.location, CGPoint(x: -4, y: -368))
            XCTAssertEqual(event.getIntegerValueField(.mouseEventDeltaX), 0)
            XCTAssertEqual(event.getIntegerValueField(.mouseEventDeltaY), 0)
            XCTAssertTrue(event.flags.contains(.maskShift))
            delivered.fulfill()
        }
        let motion = PassageMotion(moveCursor: { _ in XCTFail("Background move used a foreground warp"); return .failure },
                                   checkMissionControl: { false })
        motion.configure(routes: EdgePassage.routes(setup), displays: desk())
        motion.setAllowed(true)
        pointer.transform(.mouseMoved, try sample(6, -720, dx: -8, ms: 100), motion: motion)
        let left = try sample(-4, -720, dx: -10, ms: 108, flags: .maskShift)
        pointer.transform(.mouseMoved, left, motion: motion)
        XCTAssertEqual(left.location, CGPoint(x: -4, y: -368))
        XCTAssertEqual(left.getIntegerValueField(.mouseEventDeltaX), -10)
        wait(for: [delivered], timeout: 1)
    }

    func testActiveMapAndWindowDragsKeepDirectCursorSynchronization() throws {
        for (active, drag) in [(true, false), (false, true), (true, true)] {
            let pointer = PassagePointer { _ in XCTFail("Unexpected extra move") }
            pointer.setForeground(active)
            var moves = [CGPoint]()
            let motion = PassageMotion(moveCursor: { moves.append($0); return .success },
                                       checkMissionControl: { false })
            motion.configure(routes: EdgePassage.routes(setup), displays: desk())
            motion.setAllowed(true)
            let start = try sample(6, -720, dx: -8, ms: 100, drag: drag)
            let left = try sample(-4, -720, dx: -10, ms: 108, drag: drag)
            pointer.transform(start.type, start, motion: motion)
            pointer.transform(left.type, left, motion: motion)
            XCTAssertEqual(moves, [CGPoint(x: -4, y: -368)])
            XCTAssertEqual(left.location, moves.first)
        }
    }

    func testDifferentPixelDensitiesKeepDistanceFromPhysicalBaseAcrossHeights() throws {
        var t = setup
        t.screens[0].builtIn = true
        t.screens[1] = display("HDMI", -1619, -1080, 1920, 1080)
        t.screens[2] = display("Wide", 301, -1440, 3440, 1440)
        let screens = PhysicalDisplay.layout(t, sizes: [
            "Wide": CGSize(width: 800, height: 340), "HDMI": CGSize(width: 708, height: 400),
            "Mac": CGSize(width: 300, height: 195)
        ], adjustments: ["HDMI": DisplayCalibration(y: -30), "Mac": DisplayCalibration(x: -310)])
        for drag in [false, true] {
            for height: CGFloat in [30, 300, 720, 1060, 1150, 1400] {
                let blocked = height > 1080
                var warps = 0, resumes = 0
                let cursor = PassageCursor(warp: { _ in warps += 1; return .success },
                                           resume: { resumes += 1; return .success })
                let motion = PassageMotion(moveCursor: cursor.move, checkMissionControl: { false })
                motion.configure(routes: EdgePassage.routes(t), displays: screens)
                motion.setAllowed(true)
                func step(_ x: CGFloat, _ y: CGFloat, _ dx: Int64, _ ms: UInt64) throws -> CGPoint {
                    let e = try sample(x, y, dx: dx, ms: ms, drag: drag)
                    motion.transform(e.type, e)
                    return e.location
                }
                _ = try step(305, -height, -3, 100)
                let left = try step(blocked ? 301 : 297, -height, -8, 108)
                XCTAssertEqual(left.y, -height * 340 / 1440 * 1080 / 400, accuracy: 0.01)
                let next = try step(293, left.y, -4, 116)
                XCTAssertEqual(next, CGPoint(x: 293, y: left.y))
                let right = try step(305, next.y, 12, 124)
                XCTAssertEqual(right.y, -height, accuracy: 0.01)
                XCTAssertEqual(warps, 2)
                XCTAssertEqual(resumes, 2)
            }
        }
    }

    func testEdgePauseDoesNotAcceptOppositeDirectionOrUnrelatedWarp() {
        let start = CGPoint(x: 1, y: -720)
        XCTAssertNil(cross(start, CGPoint(x: -1, y: -720), delta: CGPoint(x: 1, y: 0), displays: desk()))
        XCTAssertNil(cross(start, CGPoint(x: -1, y: -700), delta: .zero, displays: desk()))
        XCTAssertNil(cross(start, CGPoint(x: -1, y: -720), delta: CGPoint(x: -22, y: 0), displays: desk(), delay: 2))
    }

    func testUnrelatedEdgesAndUnconnectedLaptopsRemainUntouched() throws {
        XCTAssertNil(ThreeDisplayDesk(desk()))
        let d = try threeDisplays(0)
        XCTAssertFalse(d.spansSeam)
        XCTAssertTrue(d.lines(forLaptop: true).isEmpty)
        XCTAssertNil(d.target(from: d.left, side: .bottom, mm: -20))
        let joined = try threeDisplays()
        XCTAssertNil(joined.target(from: joined.left, side: .bottom, mm: -300))
        XCTAssertNil(joined.target(from: joined.laptop, side: .left, mm: 0))
        let m = PassageMotion(checkMissionControl: { false })
        m.configure(routes: EdgePassage.routes(setup), displays: [joined.left, joined.right, joined.laptop])
        m.setAllowed(true)
        m.transform(.mouseMoved, try sample(-900, 170, dx: 0, dy: 8, ms: 50))
        let outside = try sample(-900, 171, dx: 0, dy: 8, ms: 60)
        m.transform(.mouseMoved, outside)
        XCTAssertEqual(outside.location, CGPoint(x: -900, y: 171))
    }
}
