import CoreGraphics
import Foundation

/// Actions produced by Apple Magic Mouse-inspired features.
public enum MagicMouseAction: Equatable, Sendable {
    case none
    case smartZoomIn
    case smartZoomReset
    case sendKeyCombo(KeyCombo, label: String)
    case panCanvas(deltaX: Int32, deltaY: Int32)
}

/// Implements Apple Magic Mouse-inspired capabilities for the Rapoo MT760:
/// - Smart Zoom (double-click Middle Click toggles zoom in / 100% reset)
/// - Pinch-to-Zoom simulation (`⌃ + Scroll` or `⌘ + Thumb Wheel`)
/// - Interactive Spaces scrubbing (`⌥ + Thumb Wheel`)
/// - Swipe Between Pages on rapid Thumb Wheel flick
/// - 360° Free-Axis Canvas Panning (`⌥ + Middle Drag`)
public final class MagicMouseEngine {
    private let lock = NSLock()

    // Smart Zoom state
    private var lastMiddleTapTime: Double = -10.0
    private var isSmartZoomed: Bool = false
    public var smartZoomDoubleClickWindow: Double = 0.34

    // Rapid thumb flick -> Swipe Between Pages state
    private var lastFlickTime: Double = -10.0
    private var flickDirection: Int = 0
    private var flickCount: Int = 0
    private var lastPageSwipeTime: Double = -10.0

    // Modifier cooldowns
    private var lastZoomTime: Double = -10.0
    private var lastSpaceSwitchTime: Double = -10.0

    // 360° Free-Axis Canvas Panning state
    private var isPanning: Bool = false
    private var lastPanLocation: CGPoint = .zero

    public init() {}

    public func reset() {
        lock.lock()
        isPanning = false
        flickCount = 0
        flickDirection = 0
        lock.unlock()
    }

    public var isFreeAxisPanning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isPanning
    }

    // MARK: - 1. Smart Zoom (Double-Tap Middle Click)

    /// Call on a quick Middle-Click tap. Returns `.smartZoomIn` or `.smartZoomReset`
    /// when a double-tap is detected within `smartZoomDoubleClickWindow`.
    public func handleMiddleQuickTap(timestamp: Double, config: CompanionConfig) -> MagicMouseAction {
        guard config.magicSmartZoomEnabled else { return .none }

        lock.lock()
        defer { lock.unlock() }

        let dt = timestamp - lastMiddleTapTime
        if dt > 0.04 && dt <= smartZoomDoubleClickWindow {
            lastMiddleTapTime = -10.0
            isSmartZoomed.toggle()
            return isSmartZoomed ? .smartZoomIn : .smartZoomReset
        } else {
            lastMiddleTapTime = timestamp
            return .none
        }
    }

    // MARK: - 2. Pinch-to-Zoom Simulation (Control + Scroll or Command + Thumb Wheel)

    public func handleZoomScroll(
        delta: Double,
        flags: CGEventFlags,
        isThumbWheel: Bool,
        timestamp: Double,
        config: CompanionConfig
    ) -> MagicMouseAction {
        guard config.magicPinchZoomEnabled, delta != 0 else { return .none }

        let triggered = isThumbWheel
            ? flags.contains(.maskCommand)
            : flags.contains(.maskControl)
        guard triggered else { return .none }

        lock.lock()
        defer { lock.unlock() }

        guard timestamp - lastZoomTime >= 0.065 else { return .none }
        lastZoomTime = timestamp

        return delta > 0
            ? .sendKeyCombo(.cmdPlus, label: "Pinch Zoom In (⌘+)")
            : .sendKeyCombo(.cmdMinus, label: "Pinch Zoom Out (⌘-)")
    }

    // MARK: - 3. Option + Thumb Wheel -> Switch Spaces

    public func handleOptionThumbSpaces(
        rawDelta: Double,
        flags: CGEventFlags,
        timestamp: Double,
        config: CompanionConfig
    ) -> MagicMouseAction {
        guard config.magicOptionThumbSpacesEnabled,
              rawDelta != 0,
              flags.contains(.maskAlternate) else {
            return .none
        }

        lock.lock()
        defer { lock.unlock() }

        guard timestamp - lastSpaceSwitchTime >= 0.28 else { return .none }
        lastSpaceSwitchTime = timestamp

        let directed = config.thumbWheelInvert ? -rawDelta : rawDelta
        return directed > 0
            ? .sendKeyCombo(.nextSpace, label: "Next Space (⌥ + Thumb)")
            : .sendKeyCombo(.previousSpace, label: "Previous Space (⌥ + Thumb)")
    }

    // MARK: - 4. Rapid Thumb Wheel Flick -> Swipe Between Pages

    public func handleRapidThumbPageSwipe(
        rawDelta: Double,
        timestamp: Double,
        config: CompanionConfig
    ) -> MagicMouseAction {
        guard config.magicSwipeBetweenPagesEnabled, rawDelta != 0 else { return .none }

        lock.lock()
        defer { lock.unlock() }

        guard timestamp - lastPageSwipeTime >= 0.45 else { return .none }

        let dir = rawDelta > 0 ? 1 : -1
        if dir == flickDirection && (timestamp - lastFlickTime) <= 0.14 {
            flickCount += 1
        } else {
            flickDirection = dir
            flickCount = 1
        }
        lastFlickTime = timestamp

        if flickCount >= 3 {
            flickCount = 0
            lastPageSwipeTime = timestamp
            let directed = config.thumbWheelInvert ? -dir : dir
            return directed > 0
                ? .sendKeyCombo(.cmdRightBracket, label: "Swipe Page Forward")
                : .sendKeyCombo(.cmdLeftBracket, label: "Swipe Page Back")
        }

        return .none
    }

    // MARK: - 5. 360° Free-Axis Canvas Panning (Option + Middle Drag)

    public func beginFreeAxisPanIfApplicable(
        buttonNumber: Int64,
        flags: CGEventFlags,
        location: CGPoint,
        config: CompanionConfig
    ) -> Bool {
        guard config.magicFreeAxisPanEnabled,
              buttonNumber == 2,
              flags.contains(.maskAlternate) else {
            return false
        }

        lock.lock()
        isPanning = true
        lastPanLocation = location
        lock.unlock()
        return true
    }

    public func updateFreeAxisPan(location: CGPoint) -> MagicMouseAction {
        lock.lock()
        guard isPanning else {
            lock.unlock()
            return .none
        }
        let dx = Int32(((location.x - lastPanLocation.x) * 1.35).rounded())
        let dy = Int32(((location.y - lastPanLocation.y) * 1.35).rounded())
        lastPanLocation = location
        lock.unlock()

        guard dx != 0 || dy != 0 else { return .none }
        return .panCanvas(deltaX: dx, deltaY: dy)
    }

    public func endFreeAxisPan(buttonNumber: Int64) -> Bool {
        guard buttonNumber == 2 else { return false }
        lock.lock()
        let wasPanning = isPanning
        isPanning = false
        lock.unlock()
        return wasPanning
    }
}
