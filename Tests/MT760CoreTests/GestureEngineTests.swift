import CoreGraphics
import XCTest
@testable import MT760Core

final class GestureEngineTests: XCTestCase {
    func testQuickTapReplaysNormalMiddleClick() {
        let engine = GestureEngine()
        var config = CompanionConfig()
        config.gesturesEnabled = true
        config.gestureTriggerButton = .middle
        config.gestureDragThresholdPx = 36

        let down = engine.handleButtonDown(buttonNumber: 2, location: CGPoint(x: 500, y: 500), timestamp: 1.0, config: config)
        XCTAssertEqual(down, .consume)

        let tinyMove = engine.handlePointerMove(location: CGPoint(x: 505, y: 503), config: config)
        XCTAssertEqual(tinyMove, .consume)

        let up = engine.handleButtonUp(buttonNumber: 2, timestamp: 1.1, config: config)
        XCTAssertEqual(up, .replayClick(buttonNumber: 2))
    }

    func testFourWayDragTriggersExpectedActions() {
        let engine = GestureEngine()
        var config = CompanionConfig()
        config.gesturesEnabled = true
        config.gestureTriggerButton = .middle
        config.gestureDragThresholdPx = 30

        // Drag Up (negative Y in CoreGraphics) -> Mission Control
        _ = engine.handleButtonDown(buttonNumber: 2, location: CGPoint(x: 500, y: 500), timestamp: 1.0, config: config)
        let upMove = engine.handlePointerMove(location: CGPoint(x: 502, y: 460), config: config)
        XCTAssertEqual(upMove, .trigger(direction: .up, action: .missionControl))
        XCTAssertEqual(engine.handleButtonUp(buttonNumber: 2, timestamp: 1.2, config: config), .consume)

        // Drag Down -> App Exposé
        _ = engine.handleButtonDown(buttonNumber: 2, location: CGPoint(x: 500, y: 500), timestamp: 2.0, config: config)
        let downMove = engine.handlePointerMove(location: CGPoint(x: 500, y: 545), config: config)
        XCTAssertEqual(downMove, .trigger(direction: .down, action: .appExpose))
        XCTAssertEqual(engine.handleButtonUp(buttonNumber: 2, timestamp: 2.2, config: config), .consume)

        // Drag Left -> Previous Space
        _ = engine.handleButtonDown(buttonNumber: 2, location: CGPoint(x: 500, y: 500), timestamp: 3.0, config: config)
        let leftMove = engine.handlePointerMove(location: CGPoint(x: 455, y: 500), config: config)
        XCTAssertEqual(leftMove, .trigger(direction: .left, action: .previousSpace))
        XCTAssertEqual(engine.handleButtonUp(buttonNumber: 2, timestamp: 3.2, config: config), .consume)

        // Drag Right -> Next Space
        _ = engine.handleButtonDown(buttonNumber: 2, location: CGPoint(x: 500, y: 500), timestamp: 4.0, config: config)
        let rightMove = engine.handlePointerMove(location: CGPoint(x: 545, y: 502), config: config)
        XCTAssertEqual(rightMove, .trigger(direction: .right, action: .nextSpace))
        XCTAssertEqual(engine.handleButtonUp(buttonNumber: 2, timestamp: 4.2, config: config), .consume)
    }

    func testMiddleClickAntiBounceSuppressesImmediateDoubleDown() {
        let engine = GestureEngine()
        var config = CompanionConfig()
        config.gesturesEnabled = false
        config.middleClickAntiBounceMs = 50

        XCTAssertEqual(engine.handleButtonUp(buttonNumber: 2, timestamp: 1.000, config: config), .passthrough)
        // 20ms bounce should be consumed
        XCTAssertEqual(engine.handleButtonDown(buttonNumber: 2, location: .zero, timestamp: 1.020, config: config), .consume)
        // 80ms later should pass through normally
        XCTAssertEqual(engine.handleButtonDown(buttonNumber: 2, location: .zero, timestamp: 1.080, config: config), .passthrough)
    }
}
