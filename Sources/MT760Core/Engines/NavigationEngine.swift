import Foundation

/// Outcome of handling mouse side buttons (Button 4 = Back / CG 3, Button 5 = Forward / CG 4).
public enum NavigationDecision: Equatable, Sendable {
    case passthrough
    case sendKeyCombo(KeyCombo, label: String)
}

/// Smart Universal Back & Forward dispatcher aware of the active macOS application.
public struct NavigationEngine: Sendable {
    public init() {}

    /// Resolves how to handle side button 3 (Back) or 4 (Forward) for the active app.
    public func resolve(
        buttonNumber: Int64,
        activeBundleID: String?,
        config: CompanionConfig
    ) -> NavigationDecision {
        guard config.smartNavigationEnabled else {
            return .passthrough
        }

        guard buttonNumber == 3 || buttonNumber == 4 else {
            return .passthrough
        }

        let profile = config.profile(for: activeBundleID)
        if profile?.fullPassthrough == true {
            return .passthrough
        }

        let mode = profile?.navigationMode ?? config.defaultNavigationMode
        let isBack = (buttonNumber == 3)

        switch mode {
        case .passthrough:
            return .passthrough

        case .browserCmdBrackets:
            return isBack
                ? .sendKeyCombo(.cmdLeftBracket, label: "Back (⌘[)")
                : .sendKeyCombo(.cmdRightBracket, label: "Forward (⌘])")

        case .vsCodeCtrlMinus:
            return isBack
                ? .sendKeyCombo(.ctrlMinus, label: "Back (⌃-)")
                : .sendKeyCombo(.ctrlShiftMinus, label: "Forward (⌃⇧-)")

        case .xcodeCtrlCmdArrows:
            return isBack
                ? .sendKeyCombo(.ctrlCmdLeft, label: "Back (⌃⌘←)")
                : .sendKeyCombo(.ctrlCmdRight, label: "Forward (⌃⌘→)")
        }
    }
}
