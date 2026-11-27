import XCTest
@testable import MT760Core

final class SmoothScrollEngineTests: XCTestCase {
    func testCriticallyDampedSpringConvergesSmoothlyWithZeroOvershoot() {
        let engine = SmoothScrollEngine(autoStartTimer: false)
        engine.addImpulse(deltaX: 0, deltaY: 120, preset: .trackpad, now: 1.0)

        var totalEmitted: Double = 0
        var wentIdle = false
        var previousDeltas: [Double] = []

        for i in 0..<240 {
            let t = 1.0 + Double(i + 1) / 120.0
            let out = engine.step(dt: 1.0 / 120.0, now: t)
            XCTAssertGreaterThanOrEqual(out.deltaY, 0, "Critically damped spring must never overshoot backwards")
            totalEmitted += out.deltaY
            previousDeltas.append(out.deltaY)
            if out.isIdle {
                wentIdle = true
                break
            }
        }

        XCTAssertTrue(wentIdle, "Engine should settle and suspend display link")
        XCTAssertEqual(totalEmitted, 120.0, accuracy: 0.5)
        XCTAssertEqual(engine.currentResidual.y, 0.0, accuracy: 0.001)

        // Verify the tail curves smoothly down toward 0 (last non-idle steps strictly smaller than peak)
        let peak = previousDeltas.max() ?? 0
        XCTAssertGreaterThan(peak, 1.0)
        if previousDeltas.count > 10 {
            let tailAvg = previousDeltas.suffix(5).reduce(0, +) / 5.0
            XCTAssertLessThan(tailAvg, peak * 0.15, "Tail should smoothly decelerate to a gentle stop")
        }
    }

    func testFrameRateIndependence60HzVs120Hz() {
        let engine60 = SmoothScrollEngine(autoStartTimer: false)
        let engine120 = SmoothScrollEngine(autoStartTimer: false)

        engine60.addImpulse(deltaX: 0, deltaY: 100, preset: .trackpad, now: 1.0)
        engine120.addImpulse(deltaX: 0, deltaY: 100, preset: .trackpad, now: 1.0)

        var sum60: Double = 0
        for i in 0..<15 { // 0.25s at 60Hz
            sum60 += engine60.step(dt: 1.0 / 60.0, now: 1.0 + Double(i + 1) / 60.0).deltaY
        }

        var sum120: Double = 0
        for i in 0..<30 { // 0.25s at 120Hz
            sum120 += engine120.step(dt: 1.0 / 120.0, now: 1.0 + Double(i + 1) / 120.0).deltaY
        }

        XCTAssertEqual(sum60, sum120, accuracy: 0.1, "60Hz and 120Hz ProMotion must travel identical distance in 0.25s")
    }

    func testInstantDirectionReversalCancelsOpposingMomentum() {
        let engine = SmoothScrollEngine(autoStartTimer: false)
        engine.addImpulse(deltaX: 0, deltaY: 100, preset: .fluid, now: 1.0)
        _ = engine.step(dt: 1.0 / 120.0, now: 1.008)
        XCTAssertGreaterThan(engine.currentResidual.y, 50)

        // Reverse direction immediately
        engine.addImpulse(deltaX: 0, deltaY: -40, preset: .fluid, now: 1.016)
        XCTAssertEqual(engine.currentResidual.y, -40, accuracy: 0.001)
    }

    func testLinearPresetDrainsCleanly() {
        let engine = SmoothScrollEngine(autoStartTimer: false)
        engine.addImpulse(deltaX: 50, deltaY: 0, preset: .linear, now: 1.0)
        var totalX: Double = 0
        var idle = false
        for i in 0..<120 {
            let out = engine.step(dt: 1.0 / 60.0, now: 1.0 + Double(i + 1) / 60.0)
            totalX += out.deltaX
            if out.isIdle {
                idle = true
                break
            }
        }
        XCTAssertTrue(idle)
        XCTAssertEqual(totalX, 50, accuracy: 0.5)
    }

    func testTrackpadScrollAndMomentumPhaseTransitions() {
        let engine = SmoothScrollEngine(autoStartTimer: false)
        engine.addImpulse(deltaX: 0, deltaY: 160, preset: .trackpad, now: 10.0)

        // First frame begins active trackpad scroll
        let f1 = engine.step(dt: 1.0 / 120.0, now: 10.008)
        XCTAssertEqual(f1.scrollPhase, SmoothScrollEngine.PhaseValue.began)
        XCTAssertEqual(f1.momentumPhase, SmoothScrollEngine.PhaseValue.momentumNone)

        // Second frame continues active scroll
        let f2 = engine.step(dt: 1.0 / 120.0, now: 10.016)
        XCTAssertEqual(f2.scrollPhase, SmoothScrollEngine.PhaseValue.changed)

        // After activeToMomentumDelay (>140ms), signals clean active end before entering momentumBegin
        let fMomBegin = engine.step(dt: 1.0 / 120.0, now: 10.20)
        XCTAssertTrue(fMomBegin.emitActiveEndBeforeMomentum)
        XCTAssertEqual(fMomBegin.momentumPhase, SmoothScrollEngine.PhaseValue.momentumBegin)

        let fMomCont = engine.step(dt: 1.0 / 120.0, now: 10.208)
        XCTAssertEqual(fMomCont.momentumPhase, SmoothScrollEngine.PhaseValue.momentumContinue)
    }
}
