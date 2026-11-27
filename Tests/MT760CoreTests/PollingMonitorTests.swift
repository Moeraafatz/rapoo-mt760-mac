import XCTest
@testable import MT760Core

final class PollingMonitorTests: XCTestCase {
    func testSteady125HzPollingRateAndZeroJitter() {
        let monitor = PollingMonitor()
        let interval = 0.008 // 8ms = 125 Hz
        var t = 10.0
        for _ in 0..<50 {
            monitor.recordEvent(timestamp: t)
            t += interval
        }

        let metrics = monitor.snapshot(now: t)
        XCTAssertEqual(metrics.currentHz, 125.0, accuracy: 0.5)
        XCTAssertEqual(metrics.averageIntervalMs, 8.0, accuracy: 0.05)
        XCTAssertEqual(metrics.jitterMs, 0.0, accuracy: 0.05)
    }

    func testJitterDetectedWhenIntervalsVary() {
        let monitor = PollingMonitor()
        let timestamps = [1.000, 1.008, 1.020, 1.026, 1.040, 1.047]
        for t in timestamps {
            monitor.recordEvent(timestamp: t)
        }
        let metrics = monitor.snapshot(now: 1.050)
        XCTAssertGreaterThan(metrics.currentHz, 60)
        XCTAssertGreaterThan(metrics.jitterMs, 1.0)
    }
}
