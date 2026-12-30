import XCTest
@testable import Rectangle

final class ArrangementTests: XCTestCase {
    private func screen(_ id: String, _ bounds: CGRect) -> Monitor {
        Monitor(id: id, name: id, bounds: bounds, area: bounds, builtIn: id == "Mac")
    }

    private var desk: Topology {
        Topology(screens: [
            screen("Mac", CGRect(x: 0, y: 0, width: 1512, height: 982)),
            screen("Left", CGRect(x: -1920, y: -908, width: 1920, height: 1080)),
            screen("Right", CGRect(x: 0, y: -1440, width: 3440, height: 1440))
        ])
    }

    func testMatchUsesCalibratedSplitAndPreservesPrimaryAndSizes() throws {
        let base = try XCTUnwrap(DisplayArrangement(desk))
        let screens = PhysicalDisplay.layout(desk, sizes: [
            "Left": CGSize(width: 710, height: 395), "Right": CGSize(width: 800, height: 340),
            "Mac": CGSize(width: 300, height: 195)
        ], adjustments: ["Mac": DisplayCalibration(x: -360)])
        let physical = try XCTUnwrap(ThreeDisplayDesk(screens))
        let result = try XCTUnwrap(base.matching(physical))
        XCTAssertTrue(result.valid)
        XCTAssertEqual(result.primary, "Mac")
        XCTAssertEqual(result.frames["Mac"]?.origin, .zero)
        XCTAssertEqual(result.frames["Left"]?.maxX, 554)
        XCTAssertEqual(result.frames["Right"]?.minX, 554)
        XCTAssertEqual(result.frames["Left"]?.maxY, 0)
        XCTAssertEqual(result.frames["Right"]?.maxY, 0)
        XCTAssertEqual(result.frames.mapValues(\.size), base.frames.mapValues(\.size))
    }

    func testDragEveryScreenInTwoDimensions() throws {
        let base = try XCTUnwrap(DisplayArrangement(desk))
        for id in base.frames.keys {
            for delta in [CGSize(width: -620, height: 255), CGSize(width: 2124, height: -3340),
                          CGSize(width: -3735, height: 1750), CGSize(width: 4520, height: 95)] {
                let result = try XCTUnwrap(base.dropping(id, translation: delta))
                XCTAssertTrue(result.valid)
                XCTAssertEqual(result.primary, "Mac")
                XCTAssertEqual(result.frames["Mac"]?.origin, .zero)
                XCTAssertEqual(result.frames.mapValues(\.size), base.frames.mapValues(\.size))
            }
        }
        let horizontal = try XCTUnwrap(base.dropping("Mac", translation: CGSize(width: 500, height: 12)))
        XCTAssertEqual(horizontal.frames["Right"]?.minX, -500)
        let vertical = try XCTUnwrap(base.dropping("Left", translation: CGSize(width: -20, height: -120)))
        XCTAssertEqual(vertical.frames["Left"]?.minY, -1028)
    }

    func testRejectOverlapsDisconnectedAndDuplicateIdentities() throws {
        var layout = try XCTUnwrap(DisplayArrangement(desk))
        layout.frames["Left"]?.origin.x += 5
        XCTAssertFalse(layout.valid)
        layout.frames["Left"]?.origin.x -= 50
        XCTAssertFalse(layout.valid)
        var t = desk
        t.screens[1].id = "Mac"
        XCTAssertNil(DisplayArrangement(t))
        XCTAssertNil(DisplayArrangement(Topology(screens: [desk.screens[0]])))
    }

    func testRepeatedDropsKeepEditingWithoutStartingSystemPreview() throws {
        let original = try XCTUnwrap(DisplayArrangement(desk))
        var draft = ArrangementDraft(original)
        XCTAssertFalse(draft.changed)
        XCTAssertTrue(draft.drop("Left", by: CGSize(width: 0, height: -100)))
        XCTAssertTrue(draft.drop("Left", by: CGSize(width: 0, height: -72)))
        XCTAssertEqual(draft.layout.frames["Left"]?.maxY, 0)
        XCTAssertTrue(draft.drop("Mac", by: CGSize(width: -301, height: 0)))
        XCTAssertEqual(draft.layout.frames["Right"]?.minX, 301)
        XCTAssertEqual(draft.layout.frames["Left"]?.maxX, 301)
        XCTAssertTrue(draft.changed)
        XCTAssertEqual(draft.moved, ["Left", "Mac"])
        XCTAssertEqual(draft.original, original)
        XCTAssertTrue(draft.layout.valid)
        draft.match(original)
        XCTAssertFalse(draft.changed)
        XCTAssertTrue(draft.moved.isEmpty)
    }

    func testDraftCanUndoDragByMovingBack() throws {
        let original = try XCTUnwrap(DisplayArrangement(desk))
        var draft = ArrangementDraft(original)
        XCTAssertTrue(draft.drop("Left", by: CGSize(width: 0, height: 64)))
        XCTAssertTrue(draft.drop("Left", by: CGSize(width: 0, height: -64)))
        XCTAssertFalse(draft.changed)
        XCTAssertFalse(draft.drop("Disconnected", by: CGSize(width: 30, height: 0)))
        XCTAssertEqual(draft.layout, original)
    }
}
