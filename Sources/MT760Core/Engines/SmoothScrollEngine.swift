import AppKit
import CoreGraphics
import Foundation

/// Frame-rate-independent 60Hz / 120Hz ProMotion smooth scrolling engine
/// with instant direction reversal and 0% idle CPU timer suspension.
public final class SmoothScrollEngine {
    public struct StepOutput: Equatable, Sendable {
        public let deltaX: Double
        public let deltaY: Double
        public let isIdle: Bool

        public init(deltaX: Double, deltaY: Double, isIdle: Bool) {
            self.deltaX = deltaX
            self.deltaY = deltaY
            self.isIdle = isIdle
        }
    }

    private let lock = NSLock()
    private var residualX: Double = 0
    private var residualY: Double = 0
    private var fracCarryX: Double = 0
    private var fracCarryY: Double = 0
    private var lastTickTime: Double = 0
    private var preset: SmoothScrollPreset = .balanced
    private var timer: DispatchSourceTimer?
    private var isTimerRunning: Bool = false
    private let autoStartTimer: Bool
    private let queue = DispatchQueue(label: "com.mt760companion.smoothscroll", qos: .userInteractive)

    /// Callback invoked on the high-priority scroll queue with integer pixel deltas to emit.
    public var onEmitDelta: ((_ deltaX: Int32, _ deltaY: Int32) -> Void)?

    /// Residual threshold (pixels) below which motion stops and the timer suspends.
    public static let stopEpsilon: Double = 0.25

    public init(autoStartTimer: Bool = true) {
        self.autoStartTimer = autoStartTimer
    }

    deinit {
        stopTimer()
    }

    public func updatePreset(_ newPreset: SmoothScrollPreset) {
        lock.lock()
        preset = newPreset
        lock.unlock()
    }

    /// Injects a scroll impulse in pixels. Handles instant direction reversal
    /// and wakes the display-synced timer if suspended.
    public func addImpulse(deltaX: Double, deltaY: Double, preset: SmoothScrollPreset) {
        lock.lock()
        self.preset = preset

        // Instant direction reversal: cancel opposing residual momentum immediately.
        if deltaX != 0, residualX != 0, (deltaX > 0) != (residualX > 0) {
            residualX = 0
            fracCarryX = 0
        }
        if deltaY != 0, residualY != 0, (deltaY > 0) != (residualY > 0) {
            residualY = 0
            fracCarryY = 0
        }

        residualX += deltaX
        residualY += deltaY
        let shouldWake = autoStartTimer && onEmitDelta != nil && !isTimerRunning && (abs(residualX) >= Self.stopEpsilon || abs(residualY) >= Self.stopEpsilon)
        lock.unlock()

        if shouldWake {
            startTimer()
        }
    }

    /// Pure deterministic step function (used both by the live timer and unit tests).
    public func step(dt: Double) -> StepOutput {
        lock.lock()
        defer { lock.unlock() }

        let clampedDt = min(max(dt, 1.0 / 240.0), 0.05)
        let emitX = computeAxisStep(residual: &residualX, dt: clampedDt, preset: preset)
        let emitY = computeAxisStep(residual: &residualY, dt: clampedDt, preset: preset)

        let idle = abs(residualX) < Self.stopEpsilon && abs(residualY) < Self.stopEpsilon
        if idle {
            residualX = 0
            residualY = 0
            fracCarryX = 0
            fracCarryY = 0
        }

        return StepOutput(deltaX: emitX, deltaY: emitY, isIdle: idle)
    }

    /// Immediately cancels all residual momentum and suspends the timer.
    public func reset() {
        lock.lock()
        residualX = 0
        residualY = 0
        fracCarryX = 0
        fracCarryY = 0
        lock.unlock()
        stopTimer()
    }

    public var currentResidual: (x: Double, y: Double) {
        lock.lock()
        defer { lock.unlock() }
        return (residualX, residualY)
    }

    public var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isTimerRunning
    }

    // MARK: - Private

    private func computeAxisStep(residual: inout Double, dt: Double, preset: SmoothScrollPreset) -> Double {
        guard abs(residual) >= Self.stopEpsilon else {
            let rem = residual
            residual = 0
            return rem
        }

        let stepAmount: Double
        switch preset {
        case .crisp, .balanced, .fluid:
            // Frame-rate-independent exponential smoothing: 1 - e^(-lambda * dt)
            let fraction = 1.0 - exp(-preset.decayRate * dt)
            stepAmount = residual * fraction
        case .linear:
            // Constant-velocity drain proportional to decayRate while clamped to residual
            let linearStep = max(abs(residual) * min(preset.decayRate * dt, 1.0), 220.0 * dt)
            stepAmount = residual > 0 ? min(residual, linearStep) : max(residual, -linearStep)
        }

        residual -= stepAmount
        if abs(residual) < Self.stopEpsilon {
            let finalStep = stepAmount + residual
            residual = 0
            return finalStep
        }
        return stepAmount
    }

    private func preferredRefreshRateHz() -> Double {
        if Thread.isMainThread {
            let maxFps = NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60
            return Double(max(60, min(maxFps, 120)))
        }
        var maxFps = 60
        DispatchQueue.main.sync {
            maxFps = NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60
        }
        return Double(max(60, min(maxFps, 120)))
    }

    private func startTimer() {
        let hz = preferredRefreshRateHz()
        let intervalNs = UInt64((1_000_000_000.0 / hz).rounded())

        lock.lock()
        guard !isTimerRunning else {
            lock.unlock()
            return
        }
        isTimerRunning = true
        lastTickTime = CFAbsoluteTimeGetCurrent()

        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now(), repeating: .nanoseconds(Int(intervalNs)), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            self?.handleTimerTick()
        }
        timer = t
        lock.unlock()
        t.resume()
    }

    private func stopTimer() {
        lock.lock()
        let t = timer
        timer = nil
        isTimerRunning = false
        lock.unlock()
        t?.cancel()
    }

    private func handleTimerTick() {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let dt = now - lastTickTime
        lastTickTime = now
        lock.unlock()

        let output = step(dt: dt)

        lock.lock()
        fracCarryX += output.deltaX
        fracCarryY += output.deltaY
        let intX = Int32(fracCarryX.rounded(.towardZero))
        let intY = Int32(fracCarryY.rounded(.towardZero))
        fracCarryX -= Double(intX)
        fracCarryY -= Double(intY)
        let emitCallback = onEmitDelta
        lock.unlock()

        if intX != 0 || intY != 0 {
            emitCallback?(intX, intY)
        }

        if output.isIdle {
            stopTimer()
        }
    }
}
