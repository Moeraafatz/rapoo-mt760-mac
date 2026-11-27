import Foundation
import IOKit
import IOKit.hidsystem

/// Manages the macOS mouse-only linear pointer acceleration curve via IOKit
/// (`kIOHIDMouseAccelerationType = -1.0`), without affecting Trackpad acceleration.
/// Saves and restores the user's original acceleration value cleanly on toggle-off or quit.
public final class PointerCurveManager {
    private var savedOriginalAcceleration: Double?
    private(set) public var isLinearEnabled: Bool = false

    public init() {}

    deinit {
        restoreIfNeeded()
    }

    /// Reads the current macOS mouse acceleration setting.
    public func readCurrentMouseAcceleration() -> Double? {
        let handle = NXOpenEventStatus()
        guard handle != 0 else { return nil }
        defer { NXCloseEventStatus(handle) }

        var acceleration: Double = 0
        let status = IOHIDGetAccelerationWithKey(handle, kIOHIDMouseAccelerationType as CFString, &acceleration)
        guard status == KERN_SUCCESS else { return nil }
        return acceleration
    }

    /// Applies or removes the linear mouse-only pointer curve.
    @discardableResult
    public func setLinearCurve(enabled: Bool) -> Bool {
        let handle = NXOpenEventStatus()
        guard handle != 0 else { return false }
        defer { NXCloseEventStatus(handle) }

        if enabled {
            if savedOriginalAcceleration == nil {
                var current: Double = 0
                if IOHIDGetAccelerationWithKey(handle, kIOHIDMouseAccelerationType as CFString, &current) == KERN_SUCCESS {
                    // Avoid saving -1.0 if already disabled externally.
                    savedOriginalAcceleration = (current < 0) ? 0.6875 : current
                } else {
                    savedOriginalAcceleration = 0.6875
                }
            }
            let status = IOHIDSetAccelerationWithKey(handle, kIOHIDMouseAccelerationType as CFString, -1.0)
            if status == KERN_SUCCESS {
                isLinearEnabled = true
                return true
            }
            return false
        } else {
            let restoreValue = savedOriginalAcceleration ?? 0.6875
            let status = IOHIDSetAccelerationWithKey(handle, kIOHIDMouseAccelerationType as CFString, restoreValue)
            if status == KERN_SUCCESS {
                isLinearEnabled = false
                savedOriginalAcceleration = nil
                return true
            }
            return false
        }
    }

    /// Restores the original macOS mouse acceleration if linear mode was active.
    public func restoreIfNeeded() {
        guard isLinearEnabled else { return }
        _ = setLinearCurve(enabled: false)
    }
}
