import Foundation

/// Smooth scrolling feel presets (frame-rate-independent decay parameters).
public enum SmoothScrollPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case crisp
    case balanced
    case fluid
    case linear

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .crisp: return "Crisp"
        case .balanced: return "Balanced"
        case .fluid: return "Fluid"
        case .linear: return "Linear"
        }
    }

    public var subtitle: String {
        switch self {
        case .crisp: return "Snappy response, short tail"
        case .balanced: return "Natural ProMotion glide"
        case .fluid: return "Silky long-momentum glide"
        case .linear: return "Constant-rate interpolation"
        }
    }

    /// Exponential decay rate (lambda, 1/sec) — higher = stops faster.
    public var decayRate: Double {
        switch self {
        case .crisp: return 22.0
        case .balanced: return 14.0
        case .fluid: return 8.5
        case .linear: return 16.0
        }
    }

    /// Base pixel impulse per wheel notch.
    public var pixelsPerNotch: Double {
        switch self {
        case .crisp: return 42.0
        case .balanced: return 54.0
        case .fluid: return 68.0
        case .linear: return 48.0
        }
    }
}

/// Which mouse button triggers 4-way click-and-drag gestures.
public enum GestureTriggerButton: String, Codable, CaseIterable, Identifiable, Sendable {
    case middle   // Button 2 (middle click)
    case back     // Button 3 (side back)
    case forward  // Button 4 (side forward)

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .middle: return "Middle Click"
        case .back: return "Back Button (Button 4)"
        case .forward: return "Forward Button (Button 5)"
        }
    }

    /// CoreGraphics `mouseEventButtonNumber` (0=left, 1=right, 2=middle, 3=back, 4=forward).
    public var cgButtonNumber: Int64 {
        switch self {
        case .middle: return 2
        case .back: return 3
        case .forward: return 4
        }
    }
}

/// Direction of a 4-way click-and-drag gesture.
public enum GestureDirection: String, Codable, CaseIterable, Identifiable, Sendable {
    case up
    case down
    case left
    case right

    public var id: String { rawValue }
}

/// Action executed when a 4-way drag gesture completes.
public enum GestureAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case missionControl
    case appExpose
    case previousSpace
    case nextSpace
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .previousSpace: return "Previous Space"
        case .nextSpace: return "Next Space"
        case .none: return "None"
        }
    }

    public var keyCombo: KeyCombo? {
        switch self {
        case .missionControl: return .missionControl
        case .appExpose: return .appExpose
        case .previousSpace: return .previousSpace
        case .nextSpace: return .nextSpace
        case .none: return nil
        }
    }
}

/// Complete user configuration persisted to JSON.
public struct CompanionConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool = true

    // MARK: - Vertical Scrolling
    public var smoothScrollEnabled: Bool = true
    public var smoothScrollPreset: SmoothScrollPreset = .balanced
    public var scrollSpeedMultiplier: Double = 1.0
    public var invertMouseScrollDirection: Bool = true
    public var shiftScrollHorizontal: Bool = true

    // MARK: - Hall-Effect Side Thumb Wheel
    public var thumbWheelMode: ThumbWheelMode = .horizontalScroll
    public var thumbWheelSpeed: Double = 1.0
    public var thumbWheelInvert: Bool = false
    /// Accidental-Brush Guard: requires a second thumb-wheel tick within this window
    /// (ms) or cumulative notches >= threshold before emitting output, ignoring stray brushes.
    public var thumbWheelBrushGuardEnabled: Bool = true
    public var thumbWheelBrushGuardWindowMs: Double = 180.0
    public var thumbWheelBrushGuardMinTicks: Int = 2

    // MARK: - Back & Forward Buttons
    public var smartNavigationEnabled: Bool = true
    public var defaultNavigationMode: NavigationMode = .browserCmdBrackets

    // MARK: - 4-Way Click-and-Drag Gestures
    public var gesturesEnabled: Bool = true
    public var gestureTriggerButton: GestureTriggerButton = .middle
    public var gestureDragThresholdPx: Double = 36.0
    public var middleClickAntiBounceMs: Double = 45.0
    public var gestureUpAction: GestureAction = .missionControl
    public var gestureDownAction: GestureAction = .appExpose
    public var gestureLeftAction: GestureAction = .previousSpace
    public var gestureRightAction: GestureAction = .nextSpace

    // MARK: - Pointer Curve
    public var linearPointerCurveEnabled: Bool = false

    // MARK: - Battery & Notifications
    public var showBatteryInMenuBar: Bool = true
    public var lowBatteryAlertEnabled: Bool = true
    public var lowBatteryThresholdPercent: Int = 15

    // MARK: - Per-App Profiles
    public var profiles: [AppProfile] = AppProfile.builtInProfiles

    public init() {}

    public func profile(for bundleIdentifier: String?) -> AppProfile? {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return nil }
        return profiles.first { $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
    }

    public func gestureAction(for direction: GestureDirection) -> GestureAction {
        switch direction {
        case .up: return gestureUpAction
        case .down: return gestureDownAction
        case .left: return gestureLeftAction
        case .right: return gestureRightAction
        }
    }
}
