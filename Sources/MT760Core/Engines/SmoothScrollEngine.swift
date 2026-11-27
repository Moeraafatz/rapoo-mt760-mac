import AppKit
import CoreGraphics
import CoreVideo
import Foundation

/// Native macOS continuous scroll frame matching Apple Trackpad `NSEvent.Phase` / `CGScrollPhase`.
public struct ScrollPhaseFrame: Equatable, Sendable {
    public let deltaX: Int32
    public let deltaY: Int32
    public let preciseDeltaX: Double
    public let preciseDeltaY: Double
    /// Raw `kCGScrollWheelEventScrollPhase` (0=none, 1=began, 2=changed, 4=ended).
    public let scrollPhase: Int64
    /// Raw `kCGScrollWheelEventMomentumPhase` (0=none, 1=begin, 2=continue, 3=end).
    public let momentumPhase: Int64

    public init(
        deltaX: Int32,
        deltaY: Int32,
        preciseDeltaX: Double? = nil,
        preciseDeltaY: Double? = nil,
        scrollPhase: Int64,
        momentumPhase: Int64
    ) {
        self.deltaX = deltaX
        self.deltaY = deltaY
        self.preciseDeltaX = preciseDeltaX ?? Double(deltaX)
        self.preciseDeltaY = preciseDeltaY ?? Double(deltaY)
        self.scrollPhase = scrollPhase
        self.momentumPhase = momentumPhase
    }
}

/// Hardware VSync-locked (`CVDisplayLink`) 60Hz / 120Hz ProMotion smooth scrolling engine.
///
/// Uses an analytical **Critically-Damped Spring** (`ζ = 1.0`) for C¹-continuous velocity:
/// - Smooth, responsive acceleration with zero jolt on each wheel click
/// - Zero overshoot
/// - Silky, mathematically curved deceleration tail all the way to 0 px/s
/// - Authentic Apple Trackpad `scrollPhase` and `momentumPhase` transitions
/// - 0% idle CPU (`CVDisplayLink` stops immediately when motion settles)
public final class SmoothScrollEngine {
    public struct StepOutput: Equatable, Sendable {
        public let deltaX: Double
        public let deltaY: Double
        public let scrollPhase: Int64
        public let momentumPhase: Int64
        /// True when a clean zero-delta `scrollPhase = ended` boundary frame should precede momentum.
        public let emitActiveEndBeforeMomentum: Bool
        public let isIdle: Bool

        public init(
            deltaX: Double,
            deltaY: Double,
            scrollPhase: Int64 = 0,
            momentumPhase: Int64 = 0,
            emitActiveEndBeforeMomentum: Bool = false,
            isIdle: Bool
        ) {
            self.deltaX = deltaX
            self.deltaY = deltaY
            self.scrollPhase = scrollPhase
            self.momentumPhase = momentumPhase
            self.emitActiveEndBeforeMomentum = emitActiveEndBeforeMomentum
            self.isIdle = isIdle
        }
    }

    private enum GesturePhase {
        case idle
        case activeBegan
        case activeChanged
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
    // Spring state per axis: error = (currentPos - targetPos), so positive impulse decreases error by impulse.
    private var errorX: Double = 0
    private var errorY: Double = 0
    private var velocityX: Double = 0
    private var velocityY: Double = 0
    private var fracCarryX: Double = 0
    private var fracCarryY: Double = 0
    private var lastTickTime: Double = 0
    private var lastImpulseTime: Double = 0
    private var rapidStreakCount: Int = 0
    private var gesturePhase: GesturePhase = .idle
    private var preset: SmoothScrollPreset = .trackpad

    private var displayLink: CVDisplayLink?
    private var fallbackTimer: DispatchSourceTimer?
    private var isDriverRunning: Bool = false
    private let autoStartTimer: Bool
    private let queue = DispatchQueue(label: "com.mt760companion.smoothscroll", qos: .userInteractive)

    /// Callback invoked on the high-priority scroll queue with VSync-aligned Trackpad scroll frames.
    public var onEmitFrame: ((ScrollPhaseFrame) -> Void)?

    /// Settling thresholds: motion stops cleanly only after curve glides almost completely to rest.
    public static let stopDistanceEpsilon: Double = 0.20
    public static let stopVelocityEpsilon: Double = 5.0

    /// Idle input gap before active trackpad scroll transitions cleanly into momentum coast.
    private static let activeToMomentumDelay: Double = 0.14

    public init(autoStartTimer: Bool = true) {
        self.autoStartTimer = autoStartTimer
    }

    deinit {
        stopDriver()
    }

    public func updatePreset(_ newPreset: SmoothScrollPreset) {
        lock.lock()
        preset = newPreset
        lock.unlock()
    }

    /// Injects a scroll impulse in pixels. Handles Trackpad flick acceleration,
    /// instant direction reversal, and wakes the VSync driver if idle.
    public func addImpulse(
        deltaX: Double,
        deltaY: Double,
        preset: SmoothScrollPreset,
        now: Double = CFAbsoluteTimeGetCurrent()
    ) {
        var needsMomentumEndFrame = false

        lock.lock()
        self.preset = preset

        // Instant direction reversal: zero opposing error & velocity immediately.
        let reversedX = deltaX != 0 && (
            (errorX != 0 && (deltaX > 0) == (errorX > 0)) ||
            (velocityX != 0 && (deltaX > 0) != (velocityX > 0))
        )
        let reversedY = deltaY != 0 && (
            (errorY != 0 && (deltaY > 0) == (errorY > 0)) ||
            (velocityY != 0 && (deltaY > 0) != (velocityY > 0))
        )

        if reversedX {
            errorX = 0
            velocityX = 0
            fracCarryX = 0
            rapidStreakCount = 0
        }
        if reversedY {
            errorY = 0
            velocityY = 0
            fracCarryY = 0
            rapidStreakCount = 0
        }

        // If coasting in momentum and user scrolls again, close momentum cleanly first.
        if gesturePhase == .momentumContinue {
            needsMomentumEndFrame = true
            gesturePhase = .activeBegan
        } else if gesturePhase == .idle {
            gesturePhase = .activeBegan
        }

        // Progressive Trackpad flick acceleration for rapid consecutive wheel clicks.
        let dtSinceLast = now - lastImpulseTime
        if dtSinceLast > 0 && dtSinceLast < 0.18 && !reversedX && !reversedY {
            rapidStreakCount = min(rapidStreakCount + 1, 10)
        } else {
            rapidStreakCount = 0
        }
        lastImpulseTime = now

        let boost = 1.0 + (Double(rapidStreakCount) * preset.flickAcceleration * 0.25)
        let boostedX = deltaX * boost
        let boostedY = deltaY * boost

        // Error = pos - target; adding +boosted moves target forward, so error -= boosted.
        errorX -= boostedX
        errorY -= boostedY

        // Seed a gentle initial velocity when starting from rest so frame 1 responds immediately
        // while still preserving a smooth C¹ bell-shaped curve into the decelerating tail.
        let omega = preset.decayRate
        if abs(velocityX) < 1.0 && boostedX != 0 {
            velocityX = boostedX * omega * 0.30
        }
        if abs(velocityY) < 1.0 && boostedY != 0 {
            velocityY = boostedY * omega * 0.30
        }

        let emitCallback = onEmitFrame
        let hasMotion = abs(errorX) >= Self.stopDistanceEpsilon || abs(errorY) >= Self.stopDistanceEpsilon
        let shouldWake = autoStartTimer && emitCallback != nil && !isDriverRunning && hasMotion
        lock.unlock()

        if needsMomentumEndFrame {
            emitCallback?(ScrollPhaseFrame(
                deltaX: 0,
                deltaY: 0,
                scrollPhase: PhaseValue.none,
                momentumPhase: PhaseValue.momentumEnd
            ))
        }

        if shouldWake {
            startDriver()
        }
    }

    /// Pure deterministic analytical integration step (used by both CVDisplayLink and unit tests).
    public func step(dt: Double, now: Double? = nil) -> StepOutput {
        lock.lock()
        defer { lock.unlock() }

        let clampedDt = min(max(dt, 1.0 / 240.0), 0.05)
        let emitX = stepAxis(error: &errorX, velocity: &velocityX, dt: clampedDt, preset: preset)
        let emitY = stepAxis(error: &errorY, velocity: &velocityY, dt: clampedDt, preset: preset)

        let settledX = abs(errorX) < Self.stopDistanceEpsilon && abs(velocityX) < Self.stopVelocityEpsilon
        let settledY = abs(errorY) < Self.stopDistanceEpsilon && abs(velocityY) < Self.stopVelocityEpsilon
        let idle = settledX && settledY

        var finalEmitX = emitX
        var finalEmitY = emitY
        if idle {
            // Drain tiny remaining sub-pixel cleanly so total displacement is exact.
            finalEmitX += -errorX
            finalEmitY += -errorY
            errorX = 0
            errorY = 0
            velocityX = 0
            velocityY = 0
            fracCarryX = 0
            fracCarryY = 0
        }

        let (scrollPhase, momentumPhase, emitEndFirst) = advanceGesturePhaseLocked(idle: idle, now: now)
        return StepOutput(
            deltaX: finalEmitX,
            deltaY: finalEmitY,
            scrollPhase: scrollPhase,
            momentumPhase: momentumPhase,
            emitActiveEndBeforeMomentum: emitEndFirst,
            isIdle: idle
        )
    }

    /// Immediately cancels all residual momentum and suspends the VSync driver.
    public func reset() {
        lock.lock()
        errorX = 0
        errorY = 0
        velocityX = 0
        velocityY = 0
        fracCarryX = 0
        fracCarryY = 0
        rapidStreakCount = 0
        gesturePhase = .idle
        lock.unlock()
        stopDriver()
    }

    /// Remaining scroll distance to target on each axis.
    public var currentResidual: (x: Double, y: Double) {
        lock.lock()
        defer { lock.unlock() }
        return (-errorX, -errorY)
    }

    public var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isDriverRunning
    }

    // MARK: - Analytical Critically-Damped Spring Solver

    private func stepAxis(
        error: inout Double,
        velocity: inout Double,
        dt: Double,
        preset: SmoothScrollPreset
    ) -> Double {
        if abs(error) < Self.stopDistanceEpsilon && abs(velocity) < Self.stopVelocityEpsilon {
            return 0
        }

        switch preset {
        case .trackpad, .crisp, .balanced, .fluid:
            // Analytical solution to x'' + 2ωx' + ω²x = 0 (critically damped, ζ = 1.0):
            // x(dt) = (x0 + (v0 + ω*x0) * dt) * e^(-ω*dt)
            // v(dt) = (v0 - (v0 + ω*x0) * ω * dt) * e^(-ω*dt)
            let omega = preset.decayRate
            let expTerm = exp(-omega * dt)
            let c1 = error
            let c2 = velocity + omega * error
            let newError = (c1 + c2 * dt) * expTerm
            let newVelocity = (velocity - c2 * omega * dt) * expTerm
            let displacement = newError - error
            error = newError
            velocity = newVelocity
            return displacement

        case .linear:
            let remaining = -error
            let speed = max(abs(remaining) * preset.decayRate, 260.0)
            let stepMag = min(abs(remaining), speed * dt)
            let displacement = remaining >= 0 ? stepMag : -stepMag
            error += displacement
            velocity = displacement / dt
            return displacement
        }
    }

    private func advanceGesturePhaseLocked(idle: Bool, now: Double?) -> (Int64, Int64, Bool) {
        if idle {
            let previous = gesturePhase
            gesturePhase = .idle
            switch previous {
            case .idle:
                return (PhaseValue.none, PhaseValue.momentumNone, false)
            case .activeBegan, .activeChanged:
                return (PhaseValue.ended, PhaseValue.momentumNone, false)
            case .momentumContinue:
                return (PhaseValue.none, PhaseValue.momentumEnd, false)
            }
        }

        let currentTime = now ?? CFAbsoluteTimeGetCurrent()
        let timeSinceImpulse = currentTime - lastImpulseTime

        switch gesturePhase {
        case .idle, .activeBegan:
            gesturePhase = .activeChanged
            return (PhaseValue.began, PhaseValue.momentumNone, false)

        case .activeChanged:
            if timeSinceImpulse >= Self.activeToMomentumDelay {
                gesturePhase = .momentumContinue
                // Signal caller to emit zero-delta scrollPhase=ended first, then this frame as momentumBegin.
                return (PhaseValue.none, PhaseValue.momentumBegin, true)
            }
            return (PhaseValue.changed, PhaseValue.momentumNone, false)

        case .momentumContinue:
            return (PhaseValue.none, PhaseValue.momentumContinue, false)
        }
    }

    // MARK: - VSync Driver (CVDisplayLink with DispatchSourceTimer fallback)

    private func startDriver() {
        lock.lock()
        guard !isDriverRunning else {
            lock.unlock()
            return
        }
        isDriverRunning = true
        lastTickTime = CFAbsoluteTimeGetCurrent()

        if startDisplayLinkLocked() {
            lock.unlock()
            return
        }

        // Fallback to high-resolution timer if CVDisplayLink is unavailable (e.g. headless CI).
        let hz = 60.0
        let intervalNs = UInt64((1_000_000_000.0 / hz).rounded())
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now(), repeating: .nanoseconds(Int(intervalNs)), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            self?.handleFrameTick()
        }
        fallbackTimer = t
        lock.unlock()
        t.resume()
    }

    private func startDisplayLinkLocked() -> Bool {
        var link: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&link) == kCVReturnSuccess,
              let createdLink = link else {
            return false
        }

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let status = CVDisplayLinkSetOutputCallback(
            createdLink,
            { _, _, _, _, _, userInfo in
                guard let userInfo else { return kCVReturnSuccess }
                let engine = Unmanaged<SmoothScrollEngine>.fromOpaque(userInfo).takeUnretainedValue()
                engine.queue.async {
                    engine.handleFrameTick()
                }
                return kCVReturnSuccess
            },
            refcon
        )
        guard status == kCVReturnSuccess else { return false }

        guard CVDisplayLinkStart(createdLink) == kCVReturnSuccess else { return false }
        self.displayLink = createdLink
        return true
    }

    private func stopDriver() {
        lock.lock()
        let link = displayLink
        let timer = fallbackTimer
        displayLink = nil
        fallbackTimer = nil
        isDriverRunning = false
        lock.unlock()

        if let link {
            CVDisplayLinkStop(link)
        }
        timer?.cancel()
    }

    private func handleFrameTick() {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        guard isDriverRunning else {
            lock.unlock()
            return
        }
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

        // Emit clean zero-delta scrollPhase=ended boundary before entering inertial momentum.
        if output.emitActiveEndBeforeMomentum {
            emitCallback?(ScrollPhaseFrame(
                deltaX: 0,
                deltaY: 0,
                preciseDeltaX: 0,
                preciseDeltaY: 0,
                scrollPhase: PhaseValue.ended,
                momentumPhase: PhaseValue.momentumNone
            ))
        }

        // Emit the smooth delta frame (preserving sub-pixel fractional precision for Retina displays).
        let hasDelta = intX != 0 || intY != 0 || abs(output.deltaX) >= 0.05 || abs(output.deltaY) >= 0.05
        if hasDelta && !output.isIdle {
            emitCallback?(ScrollPhaseFrame(
                deltaX: intX,
                deltaY: intY,
                preciseDeltaX: output.deltaX,
                preciseDeltaY: output.deltaY,
                scrollPhase: output.scrollPhase,
                momentumPhase: output.momentumPhase
            ))
        } else if output.isIdle {
            if intX != 0 || intY != 0 {
                let tailScrollPhase = output.momentumPhase == PhaseValue.momentumEnd ? PhaseValue.none : PhaseValue.changed
                let tailMomPhase = output.momentumPhase == PhaseValue.momentumEnd ? PhaseValue.momentumContinue : PhaseValue.momentumNone
                emitCallback?(ScrollPhaseFrame(
                    deltaX: intX,
                    deltaY: intY,
                    preciseDeltaX: output.deltaX,
                    preciseDeltaY: output.deltaY,
                    scrollPhase: tailScrollPhase,
                    momentumPhase: tailMomPhase
                ))
            }
            // Emit clean zero-delta terminal phase frame (matches real Apple Trackpad hardware).
            if output.scrollPhase == PhaseValue.ended || output.momentumPhase == PhaseValue.momentumEnd {
                emitCallback?(ScrollPhaseFrame(
                    deltaX: 0,
                    deltaY: 0,
                    preciseDeltaX: 0,
                    preciseDeltaY: 0,
                    scrollPhase: output.scrollPhase,
                    momentumPhase: output.momentumPhase
                ))
            }
            stopDriver()
        }
    }
}
