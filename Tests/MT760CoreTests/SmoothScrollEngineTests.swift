import XCTest
@testable import MT760Core

final class SmoothScrollEngineTests: XCTestCase {
    func testExponentialSmoothingConvergesAndIdles() {
        let engine = SmoothScrollEngine()
        engine.addImpulse(deltaX: 0, deltaY: 120, preset: .balanced)

        var totalEmitted: Double = 0
        var wentIdle = false
        for _ in 0..<240 {
            let out = engine.step(dt: 1.0 / 120.0)
            totalEmitted += out.deltaY
            if out.isIdle {
                wentIdle = true
                break
            }
        }

        XCTAssertTrue(wentIdle, "Engine should reach idle and suspend timer")
        XCTAssertEqual(totalEmitted, 120.0, accuracy: 1.0)
        XCTAssertEqual(engine.currentResidual.y, 0.0, accuracy: 0.001)
    }

    func testFrameRateIndependence60HzVs120Hz() {
        let engine60 = SmoothScrollEngine()
        let engine120 = SmoothScrollEngine()

        engine60.addImpulse(deltaX: 0, deltaY: 100, preset: .fluid)
        engine120.addImpulse(deltaX: 0, deltaY: 100, preset: .fluid)

        var sum60: Double = 0
        for _ in 0..<15 { // 0.25s at 60Hz
            sum60 += engine60.step(dt: 1.0 / 60.0).deltaY
        }

        var sum120: Double = 0
        for _ in 0..<30 { // 0.25s at 120Hz
            sum120 += engine120.step(dt: 1.0 / 120.0).deltaY
        }

        XCTAssertEqual(sum60, sum120, accuracy: 0.5, "60Hz and 120Hz ProMotion should travel the same distance in 0.25s")
    }

    func testInstantDirectionReversalCancelsOpposingMomentum() {
        let engine = SmoothScrollEngine()
        engine.addImpulse(deltaX: 0, deltaY: 100, preset: .fluid)
        _ = engine.step(dt: 1.0 / 120.0)
        XCTAssertGreaterThan(engine.currentResidual.y, 50)

        // Reverse direction immediately
        engine.addImpulse(deltaX: 0, deltaY: -40, preset: .fluid)
        XCTAssertEqual(engine.currentResidual.y, -40, accuracy: 0.001)
    }

    func testLinearPresetDrainsCleanly() {
        let engine = SmoothScrollEngine()
        engine.addImpulse(deltaX: 50, deltaY: 0, preset: .linear)
        var totalX: Double = 0
        var idle = false
        for _ in 0..<120 {
            let out = engine.step(dt: 1.0 / 60.0)
            totalX += out.deltaX
            if out.isIdle {
                idle = true
                break
            }
        }
        XCTAssertTrue(idle)
        XCTAssertEqual(totalX, 50, accuracy: 0.5)
    }
}
