import CoreGraphics
import Foundation

/// Outcome of feeding a mouse button or drag event into `GestureEngine`.
public enum GestureDecision: Equatable, Sendable {
    /// Event is unrelated to the configured gesture trigger; let normal handling continue.
    case passthrough
    /// Event was consumed by the gesture state machine (armed, triggered, or anti-bounced).
    case consume
    /// Drag crossed threshold; execute this gesture action and suppress the button release.
    case trigger(direction: GestureDirection, action: GestureAction)
    /// Button was pressed and released without crossing drag threshold; replay normal click.
    case replayClick(buttonNumber: Int64)
}

/// 4-way click-and-drag gesture state machine with middle-click anti-bounce filter.
public final class GestureEngine {
    private enum State {
        case idle
        case armed(origin: CGPoint, buttonNumber: Int64)
        case triggered(buttonNumber: Int64)
    }

    private var state: State = .idle
    private var lastMiddleUpTimestamp: Double = -10.0

    public init() {}

    public func reset() {
        state = .idle
    }

    public var isTrackingGesture: Bool {
        if case .idle = state { return false }
        return true
    }

    /// Handles a mouse button-down event.
    public func handleButtonDown(
        buttonNumber: Int64,
        location: CGPoint,
        timestamp: Double,
        config: CompanionConfig
    ) -> GestureDecision {
        // Middle-click anti-bounce filter (applies even when gestures are disabled).
        if buttonNumber == 2, config.middleClickAntiBounceMs > 0 {
            let elapsedMs = (timestamp - lastMiddleUpTimestamp) * 1000.0
            if elapsedMs >= 0 && elapsedMs < config.middleClickAntiBounceMs {
                return .consume
            }
        }

        guard config.gesturesEnabled, buttonNumber == config.gestureTriggerButton.cgButtonNumber else {
            return .passthrough
        }

        state = .armed(origin: location, buttonNumber: buttonNumber)
        return .consume
    }

    /// Handles mouse movement/drag while a gesture button may be held.
    public func handlePointerMove(
        location: CGPoint,
        config: CompanionConfig
    ) -> GestureDecision {
        guard case let .armed(origin, buttonNumber) = state else {
            return .passthrough
        }

        let dx = Double(location.x - origin.x)
        let dy = Double(location.y - origin.y)
        let distance = hypot(dx, dy)
        let threshold = max(12.0, config.gestureDragThresholdPx)

        guard distance >= threshold else {
            return .consume
        }

        let direction: GestureDirection
        if abs(dx) >= abs(dy) {
            direction = dx > 0 ? .right : .left
        } else {
            // CoreGraphics screen coordinates: y increases downward.
            direction = dy < 0 ? .up : .down
        }

        state = .triggered(buttonNumber: buttonNumber)
        let action = config.gestureAction(for: direction)
        return .trigger(direction: direction, action: action)
    }

    /// Handles a mouse button-up event.
    public func handleButtonUp(
        buttonNumber: Int64,
        timestamp: Double,
        config: CompanionConfig
    ) -> GestureDecision {
        if buttonNumber == 2 {
            lastMiddleUpTimestamp = timestamp
        }

        switch state {
        case .idle:
            return .passthrough

        case let .armed(_, trackedButton) where trackedButton == buttonNumber:
            state = .idle
            return .replayClick(buttonNumber: buttonNumber)

        case let .triggered(trackedButton) where trackedButton == buttonNumber:
            state = .idle
            return .consume

        default:
            return .passthrough
        }
    }
}
