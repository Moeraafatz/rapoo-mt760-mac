import XCTest
@testable import MT760Core

final class ThumbWheelEngineTests: XCTestCase {
    func testAccidentalBrushGuardIgnoresSingleStrayTick() {
        let engine = ThumbWheelEngine()
        var config = CompanionConfig()
        config.thumbWheelBrushGuardEnabled = true
        config.thumbWheelBrushGuardWindowMs = 180
        config.thumbWheelBrushGuardMinTicks = 2

        let first = engine.handleTick(rawDelta: 1, timestamp: 1.0, mode: .horizontalScroll, config: config)
        XCTAssertEqual(first, .ignoreBrush)

        // Another stray tick well after window should still be ignored
        let later = engine.handleTick(rawDelta: 1, timestamp: 2.0, mode: .horizontalScroll, config: config)
        XCTAssertEqual(later, .ignoreBrush)
    }

    func testAccidentalBrushGuardEngagesOnConfirmedScroll() {
        let engine = ThumbWheelEngine()
        var config = CompanionConfig()
        config.thumbWheelBrushGuardEnabled = true
        config.thumbWheelBrushGuardWindowMs = 180
        config.thumbWheelBrushGuardMinTicks = 2
        config.thumbWheelSpeed = 1.0
        config.thumbWheelInvert = false

        let t1 = engine.handleTick(rawDelta: 1, timestamp: 1.00, mode: .horizontalScroll, config: config)
        XCTAssertEqual(t1, .ignoreBrush)

        let t2 = engine.handleTick(rawDelta: 1, timestamp: 1.08, mode: .horizontalScroll, config: config)
        if case let .horizontalScroll(pixels) = t2 {
            XCTAssertGreaterThan(pixels, 0)
        } else {
            XCTFail("Expected horizontalScroll after 2nd tick within guard window, got \(t2)")
        }

        // Subsequent ticks while engaged emit immediately
        let t3 = engine.handleTick(rawDelta: 1, timestamp: 1.15, mode: .horizontalScroll, config: config)
        if case let .horizontalScroll(pixels) = t3 {
            XCTAssertGreaterThan(pixels, 0)
        } else {
            XCTFail("Expected immediate emission while engaged")
        }
    }

    func testVolumeHUDAndTabSwitchModes() {
        let engine = ThumbWheelEngine()
        var config = CompanionConfig()
        config.thumbWheelBrushGuardEnabled = false

        let volUp = engine.handleTick(rawDelta: 1, timestamp: 1.0, mode: .systemVolume, config: config)
        XCTAssertEqual(volUp, .sendMediaKey(.volumeUp, label: "Volume Up"))

        let volDown = engine.handleTick(rawDelta: -1, timestamp: 1.2, mode: .systemVolume, config: config)
        XCTAssertEqual(volDown, .sendMediaKey(.volumeDown, label: "Volume Down"))

        let nextTab = engine.handleTick(rawDelta: 1, timestamp: 2.0, mode: .switchTabs, config: config)
        XCTAssertEqual(nextTab, .sendKeyCombo(.cmdShiftRightBracket, label: "Next Tab"))

        let prevTab = engine.handleTick(rawDelta: -1, timestamp: 2.5, mode: .switchTabs, config: config)
        XCTAssertEqual(prevTab, .sendKeyCombo(.cmdShiftLeftBracket, label: "Previous Tab"))
    }
}
