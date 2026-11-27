import Foundation

/// Output emitted by the Hall-effect side thumb wheel engine.
public enum ThumbWheelAction: Equatable, Sendable {
    case ignoreBrush
    case horizontalScroll(pixels: Double)
    case sendKeyCombo(KeyCombo, label: String)
    case sendMediaKey(MediaKey, label: String)
}

/// Processes Hall-effect side thumb wheel ticks with Accidental-Brush Guard,
/// independent speed/invert, and remappable modes.
public final class ThumbWheelEngine {
    private var lastTickTimestamp: Double = 0
    private var ticksInWindow: Int = 0
    private var bufferedRawDelta: Double = 0
    private var isEngaged: Bool = false
    private var lastDiscreteActionTime: Double = 0

    /// Minimum interval between discrete mode actions (Switch Tabs, Spaces, Zoom)
    /// so magnetic free-spinning doesn't fire 20 tabs at once.
    public var discreteCooldownSeconds: Double = 0.14

    public init() {}

    public func reset() {
        lastTickTimestamp = 0
        ticksInWindow = 0
        bufferedRawDelta = 0
        isEngaged = false
        lastDiscreteActionTime = 0
    }

    /// Evaluates a single horizontal thumb wheel tick.
    /// - Parameters:
    ///   - rawDelta: Raw horizontal wheel delta (non-zero; sign indicates direction).
    ///   - timestamp: Monotonic timestamp in seconds.
    ///   - mode: Active thumb wheel mode (global or per-app override).
    ///   - config: Current CompanionConfig.
    public func handleTick(
        rawDelta: Double,
        timestamp: Double,
        mode: ThumbWheelMode,
        config: CompanionConfig
    ) -> ThumbWheelAction {
        guard rawDelta != 0, mode != .disabled else {
            return .ignoreBrush
        }

        let windowSec = max(0.05, config.thumbWheelBrushGuardWindowMs / 1000.0)
        let disengageSec = windowSec * 2.2

        // Reset engagement if user stopped touching the thumb wheel.
        if lastTickTimestamp > 0, (timestamp - lastTickTimestamp) > disengageSec {
            isEngaged = false
            ticksInWindow = 0
            bufferedRawDelta = 0
        }

        // Accidental-Brush Guard: ignore isolated stray brush near Back/Forward.
        if config.thumbWheelBrushGuardEnabled && !isEngaged {
            let withinWindow = lastTickTimestamp > 0 && (timestamp - lastTickTimestamp) <= windowSec
            if withinWindow {
                ticksInWindow += 1
                bufferedRawDelta += rawDelta
            } else {
                ticksInWindow = 1
                bufferedRawDelta = rawDelta
            }
            lastTickTimestamp = timestamp

            let required = max(2, config.thumbWheelBrushGuardMinTicks)
            if ticksInWindow < required {
                return .ignoreBrush
            }

            isEngaged = true
            let effectiveDelta = bufferedRawDelta
            bufferedRawDelta = 0
            return resolveAction(delta: effectiveDelta, timestamp: timestamp, mode: mode, config: config)
        }

        lastTickTimestamp = timestamp
        return resolveAction(delta: rawDelta, timestamp: timestamp, mode: mode, config: config)
    }

    private func resolveAction(
        delta: Double,
        timestamp: Double,
        mode: ThumbWheelMode,
        config: CompanionConfig
    ) -> ThumbWheelAction {
        let directed = config.thumbWheelInvert ? -delta : delta
        let positive = directed > 0

        switch mode {
        case .disabled:
            return .ignoreBrush

        case .horizontalScroll:
            let basePixels = config.smoothScrollPreset.pixelsPerNotch * 1.15
            return .horizontalScroll(pixels: directed * basePixels * config.thumbWheelSpeed)

        case .systemVolume:
            // Volume feels best with a slightly faster repeat cadence (65ms).
            if timestamp - lastDiscreteActionTime < 0.065 {
                return .ignoreBrush
            }
            lastDiscreteActionTime = timestamp
            return positive
                ? .sendMediaKey(.volumeUp, label: "Volume Up")
                : .sendMediaKey(.volumeDown, label: "Volume Down")

        case .switchTabs:
            if timestamp - lastDiscreteActionTime < discreteCooldownSeconds {
                return .ignoreBrush
            }
            lastDiscreteActionTime = timestamp
            return positive
                ? .sendKeyCombo(.cmdShiftRightBracket, label: "Next Tab")
                : .sendKeyCombo(.cmdShiftLeftBracket, label: "Previous Tab")

        case .zoom:
            if timestamp - lastDiscreteActionTime < 0.09 {
                return .ignoreBrush
            }
            lastDiscreteActionTime = timestamp
            return positive
                ? .sendKeyCombo(.cmdPlus, label: "Zoom In")
                : .sendKeyCombo(.cmdMinus, label: "Zoom Out")

        case .switchSpaces:
            if timestamp - lastDiscreteActionTime < 0.25 {
                return .ignoreBrush
            }
            lastDiscreteActionTime = timestamp
            return positive
                ? .sendKeyCombo(.nextSpace, label: "Next Space")
                : .sendKeyCombo(.previousSpace, label: "Previous Space")
        }
    }
}
