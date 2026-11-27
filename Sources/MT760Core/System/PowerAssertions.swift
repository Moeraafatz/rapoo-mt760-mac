import Foundation

/// Prevents macOS App Nap and automatic/sudden termination so the CGEventTap
/// and smooth-scroll timer remain responsive in the background on macOS 27+.
public final class PowerAssertions {
    private var activityToken: NSObjectProtocol?

    public init() {}

    public func begin() {
        let processInfo = ProcessInfo.processInfo
        processInfo.disableAutomaticTermination("MT760 Companion handles live mouse input")
        processInfo.disableSuddenTermination()

        if activityToken == nil {
            activityToken = processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                reason: "Real-time Rapoo MT760 mouse event processing"
            )
        }
    }

    public func end() {
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
        ProcessInfo.processInfo.enableSuddenTermination()
        ProcessInfo.processInfo.enableAutomaticTermination("MT760 Companion handles live mouse input")
    }

    deinit {
        end()
    }
}
