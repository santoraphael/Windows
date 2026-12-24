import AppKit
import SwiftUI
import XCTest

@testable import Rectangle

final class WorkspaceTests: XCTestCase {
    let a = CGRect(x: 0, y: 30, width: 1512, height: 930)
    let b = CGRect(x: -3440, y: -120, width: 3440, height: 1400)
    var one: Topology {
        Topology(screens: [Monitor(id: "mac", name: "Laptop", bounds: a, area: a, builtIn: true, scale: 2)])
    }
    var two: Topology { Topology(screens: one.screens + [Monitor(id: "desk", name: "External", bounds: b, area: b)]) }
    func sample(_ n: Int) -> [LiveWindow] {
        (0..<n).map { i in
            LiveWindow(
                id: UUID(), bundle: i % 2 == 0 ? "a" : "b", app: "Demo",
                rect: CGRect(x: 50 + i * 2, y: 60, width: 450, height: 400), order: i, title: "Same")
        }
    }
    func testGeometry() {
        let r = CGRect(x: -3201, y: 0, width: 1500, height: 600)
        XCTAssertEqual(FrameSpec.capture(r, in: b).frame(in: b), r)
        XCTAssertEqual(FrameSpec.capture(r, in: b, points: true).frame(in: b), r)
        XCTAssertEqual(FrameSpec(x: 0, y: 0, w: 50, h: 50, anchor: 8).frame(in: a).maxY, a.maxY)
        XCTAssertEqual(FrameSpec(x: 300, w: 300).frame(in: a), a)
        XCTAssertEqual(two.target("previous", from: a)?.area, b)
    }
    func testFiveEqualTitlesAndMissing() {
        let w = sample(5)
        let desk = Desk(name: "Equal", slots: w.map { $0.slot(two, titles: true)! })
        let links = Dictionary(uniqueKeysWithValues: zip(desk.slots.map(\.id), w.map(\.id)))
        let moves = LayoutPlanner.plan(desk, two, w.reversed(), affinity: links).moves
        XCTAssertEqual(moves.map(\.window.id), w.map(\.id))
        var rest = Array(w.dropFirst())
        rest.append(LiveWindow(id: UUID(), bundle: "c", app: "Other", rect: a, order: 0, title: "Same"))
        let plan = LayoutPlanner.plan(desk, two, rest, affinity: links)
        XCTAssertEqual(plan.missing, [desk.slots[0].id])
        XCTAssertEqual(Set(plan.moves.map(\.window.id)).count, 4)
    }
    func testWildcardAndRegex() {
        var s = Slot(bundle: "a", app: "Test", title: "[", rule: .regex)
        XCTAssertFalse(s.valid)
        s.title = "^Sa"
        let d = Desk(name: "d", slots: [Slot(bundle: "*", app: "Any", remaining: true), s])
        let plan = LayoutPlanner.plan(d, one, sample(5))
        XCTAssertEqual(plan.moves.first?.slot, s.id)
        XCTAssertEqual(plan.moves.count, 5)
    }
    func testTenReturnsAndPriority() {
        let other = Desk(name: "fallback", mode: .fallback)
        var compatible = Desk(name: "dual", topology: two, mode: .compatible)
        var exact = Desk(name: "exact", topology: two, mode: .exact)
        let memories = [Desk(name: "internal", topology: one), Desk(name: "external", topology: two)]
        for _ in 0..<10 {
            XCTAssertEqual(LayoutPlanner.profile([other], one, memories: memories)?.name, "internal")
            XCTAssertEqual(LayoutPlanner.profile([other], two, memories: memories)?.name, "external")
        }
        XCTAssertEqual(LayoutPlanner.profile([other, compatible, exact], two, memories: memories)?.id, exact.id)
        var rotated = two
        rotated.screens[1].angle = 90
        XCTAssertEqual(
            LayoutPlanner.profile([other, compatible, exact], rotated, memories: memories)?.id, compatible.id)
        rotated.screens.reverse()
        XCTAssertNotEqual(rotated.signature, two.signature)
        rotated.screens[0].id = "different"
        XCTAssertEqual(LayoutPlanner.profile([other, compatible, exact], rotated, memories: memories)?.id, other.id)
        rotated.screens.append(two.screens[1])
        XCTAssertNil(LayoutPlanner.profile([compatible, exact], rotated, memories: memories))
        rotated.screens[1].ambiguous = true
        XCTAssertNil(LayoutPlanner.profile([other], rotated, memories: memories))
        compatible.mode = .manual
        exact.mode = .manual
        XCTAssertNil(LayoutPlanner.profile([compatible, exact], two, memories: []))
    }
    func testArrowTransitions() {
        var machine = ArrowMachine()
        func press(_ code: Int, _ time: Double = 1, _ key: String = "w") -> WindowAction? {
            machine.step(code, window: key, time: time, policy: .cycle, corners: true, timeout: 1.5)
        }
        XCTAssertEqual(press(124), .rightHalf)
        XCTAssertEqual(press(126), .topRight)
        XCTAssertEqual(press(123), .leftHalf)
        XCTAssertEqual(press(123), .firstTwoThirds)
        XCTAssertEqual(press(123), .firstThird)
        XCTAssertEqual(press(125, 1, "other"), .restore)
        XCTAssertEqual(press(123), .leftHalf)
        XCTAssertEqual(press(126, 6), .maximize)
    }
    func testPersistence() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = LayoutRepository(directory: dir)
        let desk = Desk(name: "Example", slots: sample(5).compactMap { $0.slot(two) }, topology: two)
        try repo.save(LibraryFile(layouts: [desk]), as: "layouts")
        XCTAssertThrowsError(try repo.save(LibraryFile(schemaVersion: 2), as: "layouts"))
        XCTAssertThrowsError(try repo.save(LibraryFile(layouts: [desk, desk]), as: "layouts"))
        let loaded = try repo.read(repo.url("layouts"))
        XCTAssertEqual(loaded.layouts.first?.id, desk.id)
        XCTAssertFalse(try String(contentsOf: repo.url("layouts"), encoding: .utf8).contains("Same"))
        try repo.save(LibraryFile(), as: "layouts", backup: true)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 2)
    }
    func testPartialFailureAndCancellation() {
        let p = LayoutPlanner.plan(
            Desk(name: "all", slots: [Slot(bundle: "*", app: "*", remaining: true)]), one, sample(5))
        let token = OperationEpoch()
        var writes = 0
        let result = LayoutExecutor.run(p, cancelled: { token.current != 0 }) { m in
            writes += 1
            if writes == 1 { return nil }
            if writes == 3 {
                token.invalidate()
                return a
            }
            return m.frame
        }
        XCTAssertEqual(result.results.map(\.1), [.failed, .applied, .limited, .cancelled])
        XCTAssertEqual(writes, 3)
    }
    func testPlanningCost() {
        for count in [5, 20, 100] {
            let w = sample(count)
            let desk = Desk(name: "Perf", slots: w.compactMap { $0.slot(two) })
            let links = Dictionary(uniqueKeysWithValues: zip(desk.slots.map(\.id), w.map(\.id)))
            var values = [Double]()
            for _ in 0..<21 {
                let start = ProcessInfo.processInfo.systemUptime
                let plan = LayoutPlanner.plan(desk, two, w, affinity: links)
                let report = LayoutExecutor.run(plan, cancelled: { false }) { _ in
                    XCTFail("Unexpected write")
                    return nil
                }
                values.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
                XCTAssertEqual(report.results.count, count)
            }
            print("WINDOWS_METRIC n=\(count) median_ms=\(values.sorted()[10]) p95_ms=\(values.sorted()[19])")
        }
    }

    @MainActor func testTemporaryAppKitWindows() throws {
        let t = ScreenTopologyService.current()
        print("WINDOWS_PHYSICAL displays=\(t.screens.count) AX=\(AXIsProcessTrusted())")
        try XCTSkipIf(t.screens.count < 2, "Requires two active displays")
        var windows = [UUID: NSWindow]()
        defer { windows.values.forEach { $0.close() } }
        var live = [LiveWindow]()
        for i in 0..<5 {
            let a = t.screens[i % 2].area
            let rect = CGRect(
                x: a.minX + 40 + CGFloat(i * 40), y: a.minY + 50 + CGFloat(i * 20), width: 350, height: 260)
            let window = NSWindow(
                contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "Windows · XCTest"
            window.setFrame(rect.screenFlipped, display: true)
            window.orderFront(nil)
            let id = UUID()
            windows[id] = window
            live.append(
                LiveWindow(
                    id: id, bundle: "fixture", app: "Demo", rect: window.frame.screenFlipped, order: i,
                    title: window.title))
        }
        let desk = Desk(name: "Demo", slots: live.compactMap { $0.slot(t, titles: true) }, topology: t)
        let links = Dictionary(uniqueKeysWithValues: zip(desk.slots.map(\.id), live.map(\.id)))
        for i in live.indices {
            let window = windows[live[i].id]!
            let rect = CGRect(x: t.screens[0].area.minX + 100, y: t.screens[0].area.minY + 80, width: 390, height: 300)
            window.setFrame(rect.screenFlipped, display: true)
            live[i].rect = window.frame.screenFlipped
        }
        let start = ProcessInfo.processInfo.systemUptime
        let plan = LayoutPlanner.plan(desk, t, live.reversed(), affinity: links)
        let report = LayoutExecutor.run(plan, cancelled: { false }) { move in
            let window = windows[move.window.id]!
            window.setFrame(move.frame.screenFlipped, display: true)
            return window.frame.screenFlipped
        }
        print("WINDOWS_APPKIT five_ms=\((ProcessInfo.processInfo.systemUptime-start)*1000)")
        XCTAssertEqual(report.results.map(\.1), Array(repeating: .applied, count: 5))
        XCTAssertEqual(report.moved.count, 5)
        XCTAssertEqual(Set(windows.values.compactMap { $0.screen }).count, 2)
    }
}

extension WorkspaceTests {
    func testFreeSpaceAndUnavailable() {
        let r = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let b = CGRect(x: 720, y: 0, width: 480, height: 800)
        XCTAssertEqual(FreeSpace.best(in: r, obstacles: [b], minimum: .zero, right: false)?.width, 720)
        XCTAssertNil(FreeSpace.best(in: r, obstacles: [b], minimum: .zero, right: true))
        XCTAssertNil(FreeSpace.best(in: r, obstacles: [b], minimum: CGSize(width: 800, height: 300), right: false))
    }
    func testDirectionsAndGrid() {
        XCTAssertEqual(DirectionalGesture.sector(1, 1), 1)
        XCTAssertEqual(DirectionalGesture.sector(-1, -1), 5)
        for n in [2, 3, 4, 5] {
            let zones = WorkspaceActions.grid(n, n)
            let frames = zones.compactMap { $0.slots.first?.frame.frame(in: b) }
            XCTAssertEqual(frames.count, n * n)
            XCTAssertEqual(frames.reduce(CGFloat(0)) { $0 + $1.width * $1.height }, b.width * b.height)
            XCTAssertEqual(Set(zones.map(\.id)).count, n * n)
        }
    }
}

extension WorkspaceTests {
    func testExampleAndPrivacy() throws {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/Perfis.json")
        let profiles = try LayoutRepository().read(path).layouts
        XCTAssertEqual(profiles.map { $0.slots.count }, [2, 3, 4])
        XCTAssertTrue(profiles.allSatisfy { !$0.launch && $0.mode == .manual })
        XCTAssertEqual(two.target(profiles[1].slots[0].target, from: .zero)?.id, "desk")
        var personal = Desk(
            name: "Work", slots: [Slot(bundle: "app", app: "Demo", target: "desk", title: "sensitive", rule: .exact)],
            topology: two, mode: .exact, launch: true, others: .hide)
        personal.slots[0].variant = ["desk": FrameSpec()]
        let portable = personal.portable()
        let data = try JSONEncoder().encode(portable)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("sensitive"))
        XCTAssertFalse(text.contains("desk"))
        XCTAssertEqual(portable.slots.first?.target, "index:0")
        XCTAssertEqual(portable.mode, .manual)
        XCTAssertEqual(portable.others, .keep)
        XCTAssertFalse(portable.launch)
    }
    func testMigrationAndBrokenData() throws {
        let legacy = #"{"version":"114","bundleId":"com.knollsoft.Rectangle","defaults":{},"shortcuts":{}}"#
        XCTAssertNil(try XCTUnwrap(Defaults.convert(jsonString: legacy)).schemaVersion)
        XCTAssertEqual(try XCTUnwrap(Defaults.convert(jsonString: XCTUnwrap(Defaults.encoded()))).schemaVersion, 1)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = LayoutRepository(directory: dir)
        try repo.save(LibraryFile(layouts: [Desk(name: "Safe")]), as: "layouts")
        let original = try Data(contentsOf: repo.url("layouts"))
        try Data("invalid".utf8).write(to: repo.url("input"))
        XCTAssertThrowsError(try repo.read(repo.url("input")))
        XCTAssertEqual(try Data(contentsOf: repo.url("layouts")), original)
    }
}

extension WorkspaceTests {
    func testTenSimulatedRoundTripsNoWritesOnReplay() throws {
        let original = sample(5).enumerated().map { i, w in
            var item = w
            if i < 3 { item.rect = CGRect(x: -3200 + CGFloat(i * 620), y: 20, width: 600, height: 650) }
            return item
        }
        let external = Desk(name: "external", slots: original.compactMap { $0.slot(two) }, topology: two)
        let pinned = Dictionary(uniqueKeysWithValues: zip(external.slots.map(\.id), original.map(\.id)))
        let encoded = try JSONEncoder().encode(external)
        for i in 0..<10 {
            var windows = original
            for n in windows.indices {
                windows[n].rect = CGRect(x: 50 + i * 10, y: 90 + n * 10, width: 350, height: 500)
            }
            let internalOnly = Desk(name: "laptop", slots: windows.compactMap { $0.slot(one) }, topology: one)
            let saved = try JSONDecoder().decode(Desk.self, from: encoded)
            let matching = try XCTUnwrap(LayoutPlanner.profile([], two, memories: [saved, internalOnly]))
            let plan = LayoutPlanner.plan(matching, two, windows.reversed(), affinity: pinned)
            let report = LayoutExecutor.run(plan, cancelled: { false }) { move in
                let index = windows.firstIndex(where: { $0.id == move.window.id })!
                windows[index].rect = move.frame
                return move.frame
            }
            XCTAssertEqual(report.moved.count, 5)
            XCTAssertEqual(windows.map(\.rect), original.map(\.rect))
            let again = LayoutPlanner.plan(matching, two, windows, affinity: pinned)
            _ = LayoutExecutor.run(again, cancelled: { false }) { _ in
                XCTFail("Redundant AX write")
                return nil
            }
        }
    }
    @MainActor func testRealTopologyAndSettings() throws {
        let t = ScreenTopologyService.current()
        XCTAssertFalse(t.screens.isEmpty)
        for s in t.screens { XCTAssertTrue(s.bounds.contains(s.area)) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = LayoutRepository(directory: dir)
        let d = Desk(name: "Demo", slots: sample(5).compactMap { $0.slot(t) }, topology: t, mode: .exact)
        try repo.save(LibraryFile(layouts: [d]), as: "layouts")
        let model = LayoutCoordinator(repository: repo)
        model.topology = t
        XCTAssertEqual(model.automatic(t)?.id, d.id)
        let root = NSHostingView(rootView: WorkspaceView(model: model))
        root.frame = NSRect(x: 0, y: 0, width: 960, height: 625)
        root.layoutSubtreeIfNeeded()
        XCTAssertFalse(root.fittingSize.width.isNaN)
        XCTAssertEqual(model.selected, d.id)
    }
    func testSimulatedIdleSamples() {
        for count in [5, 20, 100] {
            let inventory = sample(count)
            let d = Desk(name: "Synthetic", slots: inventory.compactMap { $0.slot(two) })
            let plan = LayoutPlanner.plan(d, two, inventory)
            withExtendedLifetime((d, inventory, plan)) {
                var before = rusage()
                var after = rusage()
                getrusage(RUSAGE_SELF, &before)
                let start = ProcessInfo.processInfo.systemUptime
                Thread.sleep(forTimeInterval: 0.35)
                getrusage(RUSAGE_SELF, &after)
                func cpu(_ info: rusage) -> Double {
                    let sec = info.ru_utime.tv_sec + info.ru_stime.tv_sec
                    let micros = info.ru_utime.tv_usec + info.ru_stime.tv_usec
                    return Double(sec) + Double(micros) / 1e6
                }
                print(
                    "WINDOWS_IDLE n=\(count) host_cpu_pct=\((cpu(after)-cpu(before))*100/(ProcessInfo.processInfo.systemUptime-start)) host_peak_rss=\(after.ru_maxrss)"
                )
            }
        }
    }
}
