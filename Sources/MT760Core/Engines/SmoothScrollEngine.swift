import AppKit
import CoreGraphics
import Foundation

/// Native macOS continuous scroll phases matching `NSEvent.Phase` / `CGScrollPhase`.
public struct ScrollPhaseFrame: Equatable, Sendable {
    public let deltaX: Int32
    public let deltaY: Int32
    /// Raw `kCGScrollWheelEventScrollPhase` (0=none, 1=began, 2=changed, 4=ended).
    public let scrollPhase: Int64
    /// Raw `kCGScrollWheelEventMomentumPhase` (0=none, 1=begin, 2=continue, 3=end).
    public let momentumPhase: Int64

    public init(deltaX: Int32, deltaY: Int32, scrollPhase: Int64, momentumPhase: Int64) {
        self.deltaX = deltaX
        self.deltaY = deltaY
        self.scrollPhase = scrollPhase
        self.momentumPhase = momentumPhase
    }
}

/// Frame-rate-independent 60Hz / 120Hz ProMotion smooth scrolling engine
/// that synthesizes authentic MacBook Trackpad continuous scroll & momentum phases
/// (enabling native macOS rubber-band overscroll, elastic bounce, and inertial coasting)
/// with instant direction reversal and 0% idle CPU timer suspension.
public final class SmoothScrollEngine {
    public struct StepOutput: Equatable, Sendable {
        public let deltaX: Double
        public let deltaY: Double
        public let scrollPhase: Int64
        public let momentumPhase: Int64
        public let isIdle: Bool

        public init(
            deltaX: Double,
            deltaY: Double,
            scrollPhase: Int64 = 0,
            momentumPhase: Int64 = 0,
            isIdle: Bool
        ) {
            self.deltaX = deltaX
            self.deltaY = deltaY
            self.scrollPhase = scrollPhase
            self.momentumPhase = momentumPhase
            self.isIdle = isIdle
        }
    }

    private enum GesturePhase {
        case idle
        case activeBegan
        case activeChanged
        case momentumBegin
        case momentumContinue
    }

    // CGScrollPhase & CGMomentumScrollPhase raw values
    public enum PhaseValue {
        public static let none: Int64 = 0
        public static let began: Int64 = 1
        public static let changed: Int64 = 2
        public static let ended: Int64 = 4

        public static let momentumNone: Int64 = 0
        public static let momentumBegin: Int64 = 1
        public static let momentumContinue: Int64 = 2
        public static let momentumEnd: Int64 = 3
    }

    private let lock = NSLock()
    private var residualX: Double = 0
    private var residualY: Double = 0
    private var fracCarryX: Double = 0
    private var fracCarryY: Double = 0
    private var lastTickTime: Double = 0
    private var lastImpulseTime: Double = 0
    private var rapidStreakCount: Int = 0
    private var gesturePhase: GesturePhase = .idle
    private var preset: SmoothScrollPreset = .trackpad
    private var timer: DispatchSourceTimer?
    private var isTimerRunning: Bool = false
    private let autoStartTimer: Bool
    private let queue = DispatchQueue(label: "com.mt760companion.smoothscroll", qos: .userInteractive)

    /// Callback invoked on the high-priority scroll queue with Trackpad-phase scroll frames.
    public var onEmitFrame: ((ScrollPhaseFrame) -> Void)?

    /// Residual threshold (pixels) below which motion stops and the timer suspends.
    public static let stopEpsilon: Double = 0.25

    /// Time without new wheel ticks before transitioning from active scroll into inertial momentum coasting.
    private static let activeToMomentumDelay: Double = 0.085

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

    /// Injects a scroll impulse in pixels. Handles Trackpad-style flick acceleration,
    /// instant direction reversal, and wakes the display-synced timer if suspended.
    public func addImpulse(deltaX: Double, deltaY: Double, preset: SmoothScrollPreset, now: Double = CFAbsoluteTimeGetCurrent()) {
        var needsMomentumEndFrame = false

        lock.lock()
        self.preset = preset

        // Instant direction reversal: cancel opposing residual momentum immediately.
        let reversedX = deltaX != 0 && residualX != 0 && ((deltaX > 0) != (residualX > 0))
        let reversedY = deltaY != 0 && residualY != 0 && ((deltaY > 0) != (residualY > 0))
        if reversedX {
            residualX = 0
            fracCarryX = 0
            rapidStreakCount = 0
        }
        if reversedY {
            residualY = 0
            fracCarryY = 0
            rapidStreakCount = 0
        }

        // If we were coasting in momentum and user flicked again, cleanly close momentum first.
        if gesturePhase == .momentumBegin || gesturePhase == .momentumContinue {
            needsMomentumEndFrame = true
            gesturePhase = .activeBegan
        } else if gesturePhase == .idle {
            gesturePhase = .activeBegan
        }

        // Progressive Trackpad-style flick acceleration on rapid consecutive notches.
        let dtSinceLast = now - lastImpulseTime
        if dtSinceLast > 0 && dtSinceLast < 0.16 && !reversedX && !reversedY {
            rapidStreakCount = min(rapidStreakCount + 1, 8)
        } else {
            rapidStreakCount = 0
        }
        lastImpulseTime = now

        let boost = 1.0 + (Double(rapidStreakCount) * preset.flickAcceleration * 0.28)
        residualX += deltaX * boost
        residualY += deltaY * boost

        let emitCallback = onEmitFrame
        let shouldWake = autoStartTimer && emitCallback != nil && !isTimerRunning && (abs(residualX) >= Self.stopEpsilon || abs(residualY) >= Self.stopEpsilon)
        lock.unlock()

        if needsMomentumEndFrame {
            emitCallback?(ScrollPhaseFrame(deltaX: 0, deltaY: 0, scrollPhase: PhaseValue.none, momentumPhase: PhaseValue.momentumEnd))
        }

        if shouldWake {
            startTimer()
        }
    }

    /// Pure deterministic step function (used both by the live timer and unit tests).
    public func step(dt: Double, now: Double? = nil) -> StepOutput {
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

        let (scrollPhase, momentumPhase) = advanceGesturePhaseLocked(idle: idle, now: now)
        return StepOutput(
            deltaX: emitX,
            deltaY: emitY,
            scrollPhase: scrollPhase,
            momentumPhase: momentumPhase,
            isIdle: idle
        )
    }

    /// Immediately cancels all residual momentum and suspends the timer.
    public func reset() {
        lock.lock()
        residualX = 0
        residualY = 0
        fracCarryX = 0
        fracCarryY = 0
        rapidStreakCount = 0
        gesturePhase = .idle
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

    private func advanceGesturePhaseLocked(idle: Bool, now: Double?) -> (Int64, Int64) {
        if idle {
            let previous = gesturePhase
            gesturePhase = .idle
            switch previous {
            case .idle:
                return (PhaseValue.none, PhaseValue.momentumNone)
            case .activeBegan, .activeChanged:
                return (PhaseValue.ended, PhaseValue.momentumNone)
            case .momentumBegin, .momentumContinue:
                return (PhaseValue.none, PhaseValue.momentumEnd)
            }
        }

        let currentTime = now ?? CFAbsoluteTimeGetCurrent()
        let timeSinceImpulse = currentTime - lastImpulseTime

        switch gesturePhase {
        case .idle, .activeBegan:
            gesturePhase = .activeChanged
            return (PhaseValue.began, PhaseValue.momentumNone)

        case .activeChanged:
            if timeSinceImpulse >= Self.activeToMomentumDelay {
                gesturePhase = .momentumBegin
                return (PhaseValue.ended, PhaseValue.momentumNone)
            }
            return (PhaseValue.changed, PhaseValue.momentumNone)

        case .momentumBegin:
            gesturePhase = .momentumContinue
            return (PhaseValue.none, PhaseValue.momentumBegin)

        case .momentumContinue:
            return (PhaseValue.none, PhaseValue.momentumContinue)
        }
    }

    private func computeAxisStep(residual: inout Double, dt: Double, preset: SmoothScrollPreset) -> Double {
        guard abs(residual) >= Self.stopEpsilon else {
            let rem = residual
            residual = 0
            return rem
        }

        let stepAmount: Double
        switch preset {
        case .trackpad, .crisp, .balanced, .fluid:
            // Frame-rate-independent exponential smoothing: 1 - e^(-lambda * dt)
            let fraction = 1.0 - exp(-preset.decayRate * dt)
            stepAmount = residual * fraction
        case .linear:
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

        let output = step(dt: dt, now: now)

        lock.lock()
        fracCarryX += output.deltaX
        fracCarryY += output.deltaY
        let intX = Int32(fracCarryX.rounded(.towardZero))
        let intY = Int32(fracCarryY.rounded(.towardZero))
        fracCarryX -= Double(intX)
        fracCarryY -= Double(intY)
        let emitCallback = onEmitFrame
        lock.unlock()

        let isPhaseTransition = output.scrollPhase == PhaseValue.began
            || output.scrollPhase == PhaseValue.ended
            || output.momentumPhase == PhaseValue.momentumBegin
            || output.momentumPhase == PhaseValue.momentumEnd

        if intX != 0 || intY != 0 || isPhaseTransition {
            emitCallback?(ScrollPhaseFrame(
                deltaX: intX,
                deltaY: intY,
                scrollPhase: output.scrollPhase,
                momentumPhase: output.momentumPhase
            ))
        }

        if output.isIdle {
            stopTimer()
        }
    }
}
