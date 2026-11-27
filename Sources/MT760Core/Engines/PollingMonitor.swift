import Foundation

/// Computes live mouse polling rate (Hz) and inter-event interval jitter (ms)
/// from incoming HID / CGEvent timestamps.
public final class PollingMonitor {
    private let lock = NSLock()
    private var timestamps: [Double] = []
    private var peakHz: Double = 0
    private let windowSeconds: Double
    private let maxSamples: Int
    /// Gaps longer than this (seconds) represent mouse stillness, not polling jitter.
    private let maxActiveIntervalSeconds: Double = 0.12

    public init(windowSeconds: Double = 1.0, maxSamples: Int = 512) {
        self.windowSeconds = windowSeconds
        self.maxSamples = maxSamples
    }

    public func recordEvent(timestamp: Double) {
        lock.lock()
        defer { lock.unlock() }

        timestamps.append(timestamp)
        pruneLocked(now: timestamp)
    }

    public func reset() {
        lock.lock()
        timestamps.removeAll(keepingCapacity: true)
        peakHz = 0
        lock.unlock()
    }

    public func snapshot(now: Double) -> PollingMetrics {
        lock.lock()
        defer { lock.unlock() }

        pruneLocked(now: now)
        guard timestamps.count >= 2 else {
            return PollingMetrics(
                currentHz: 0,
                peakHz: peakHz,
                averageIntervalMs: 0,
                jitterMs: 0,
                sampleCount: timestamps.count
            )
        }

        var intervalsMs: [Double] = []
        intervalsMs.reserveCapacity(timestamps.count - 1)
        for i in 1..<timestamps.count {
            let dt = timestamps[i] - timestamps[i - 1]
            if dt > 0.0002 && dt <= maxActiveIntervalSeconds {
                intervalsMs.append(dt * 1000.0)
            }
        }

        guard !intervalsMs.isEmpty else {
            return PollingMetrics(
                currentHz: 0,
                peakHz: peakHz,
                averageIntervalMs: 0,
                jitterMs: 0,
                sampleCount: timestamps.count
            )
        }

        let avgMs = intervalsMs.reduce(0, +) / Double(intervalsMs.count)
        let hz = avgMs > 0 ? (1000.0 / avgMs) : 0
        if hz > peakHz {
            peakHz = hz
        }

        let variance = intervalsMs.reduce(0.0) { acc, value in
            let diff = value - avgMs
            return acc + diff * diff
        } / Double(intervalsMs.count)
        let jitterMs = sqrt(variance)

        return PollingMetrics(
            currentHz: hz,
            peakHz: peakHz,
            averageIntervalMs: avgMs,
            jitterMs: jitterMs,
            sampleCount: intervalsMs.count
        )
    }

    private func pruneLocked(now: Double) {
        let cutoff = now - windowSeconds
        if let firstValid = timestamps.firstIndex(where: { $0 >= cutoff }) {
            if firstValid > 0 {
                timestamps.removeFirst(firstValid)
            }
        } else {
            timestamps.removeAll(keepingCapacity: true)
        }
        if timestamps.count > maxSamples {
            timestamps.removeFirst(timestamps.count - maxSamples)
        }
    }
}
