import Foundation
import ServiceManagement

/// Manages macOS Launch at Login via `SMAppService.mainApp` (macOS 13+).
public final class LaunchAtLoginManager {
    public init() {}

    public var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    public var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Enabled"
        case .requiresApproval:
            return "Requires Approval in System Settings → Login Items"
        case .notRegistered:
            return "Off"
        case .notFound:
            return "Install in /Applications to enable"
        @unknown default:
            return "Unknown"
        }
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            return true
        } catch {
            return false
        }
    }
}
