import CoreGraphics
import XCTest
@testable import MT760Core

final class MagicMouseEngineTests: XCTestCase {
    func testSmartZoomDoubleClickTogglesZoomInAndReset() {
        let engine = MagicMouseEngine()
        var config = CompanionConfig()
        config.magicSmartZoomEnabled = true

        // First tap arms double-click
        XCTAssertEqual(engine.handleMiddleQuickTap(timestamp: 1.00, config: config), .none)
        // Second tap within 340ms zooms in
        XCTAssertEqual(engine.handleMiddleQuickTap(timestamp: 1.20, config: config), .smartZoomIn)
        // Next double-click resets to 100%
        XCTAssertEqual(engine.handleMiddleQuickTap(timestamp: 2.00, config: config), .none)
        XCTAssertEqual(engine.handleMiddleQuickTap(timestamp: 2.18, config: config), .smartZoomReset)
    }

    func testPinchZoomModifiers() {
        let engine = MagicMouseEngine()
        var config = CompanionConfig()
        config.magicPinchZoomEnabled = true

        let zoomIn = engine.handleZoomScroll(delta: 1, flags: .maskControl, isThumbWheel: false, timestamp: 1.0, config: config)
        XCTAssertEqual(zoomIn, .sendKeyCombo(.cmdPlus, label: "Pinch Zoom In (⌘+)"))

        let zoomOut = engine.handleZoomScroll(delta: -1, flags: .maskCommand, isThumbWheel: true, timestamp: 1.2, config: config)
        XCTAssertEqual(zoomOut, .sendKeyCombo(.cmdMinus, label: "Pinch Zoom Out (⌘-)"))
    }

    func testOptionThumbWheelSwitchesSpaces() {
        let engine = MagicMouseEngine()
        var config = CompanionConfig()
        config.magicOptionThumbSpacesEnabled = true

        let next = engine.handleOptionThumbSpaces(rawDelta: 1, flags: .maskAlternate, timestamp: 1.0, config: config)
        XCTAssertEqual(next, .sendKeyCombo(.nextSpace, label: "Next Space (⌥ + Thumb)"))

        let prev = engine.handleOptionThumbSpaces(rawDelta: -1, flags: .maskAlternate, timestamp: 1.5, config: config)
        XCTAssertEqual(prev, .sendKeyCombo(.previousSpace, label: "Previous Space (⌥ + Thumb)"))
    }

    func testRapidThumbFlickSwipesPages() {
        let engine = MagicMouseEngine()
        var config = CompanionConfig()
        config.magicSwipeBetweenPagesEnabled = true

        XCTAssertEqual(engine.handleRapidThumbPageSwipe(rawDelta: 1, timestamp: 1.00, config: config), .none)
        XCTAssertEqual(engine.handleRapidThumbPageSwipe(rawDelta: 1, timestamp: 1.05, config: config), .none)
        XCTAssertEqual(
            engine.handleRapidThumbPageSwipe(rawDelta: 1, timestamp: 1.10, config: config),
            .sendKeyCombo(.cmdRightBracket, label: "Swipe Page Forward")
        )
    }

    func testFreeAxisCanvasPanning() {
        let engine = MagicMouseEngine()
        var config = CompanionConfig()
        config.magicFreeAxisPanEnabled = true

        let started = engine.beginFreeAxisPanIfApplicable(
            buttonNumber: 2,
            flags: .maskAlternate,
            location: CGPoint(x: 100, y: 100),
            config: config
        )
        XCTAssertTrue(started)
        XCTAssertTrue(engine.isFreeAxisPanning)

        let action = engine.updateFreeAxisPan(location: CGPoint(x: 120, y: 80))
        if case let .panCanvas(dx, dy) = action {
            XCTAssertGreaterThan(dx, 0)
            XCTAssertLessThan(dy, 0)
        } else {
            XCTFail("Expected panCanvas action")
        }

        XCTAssertTrue(engine.endFreeAxisPan(buttonNumber: 2))
        XCTAssertFalse(engine.isFreeAxisPanning)
    }
}
