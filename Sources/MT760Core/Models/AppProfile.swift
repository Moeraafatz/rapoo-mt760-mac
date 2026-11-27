import Foundation

/// How Buttons 4 & 5 (Back / Forward) should be dispatched for a given application.
public enum NavigationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case browserCmdBrackets      // ⌘[ and ⌘]
    case vsCodeCtrlMinus         // ⌃- and ⌃⇧-
    case xcodeCtrlCmdArrows      // ⌃⌘← and ⌃⌘→
    case passthrough             // Do not intercept; pass raw button 4/5 through

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .browserCmdBrackets: return "Standard (⌘[ / ⌘])"
        case .vsCodeCtrlMinus: return "VS Code / Cursor (⌃- / ⌃⇧-)"
        case .xcodeCtrlCmdArrows: return "Xcode (⌃⌘← / ⌃⌘→)"
        case .passthrough: return "Native Passthrough"
        }
    }
}

/// Action mapped to the Hall-effect side thumb wheel.
public enum ThumbWheelMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case horizontalScroll
    case switchTabs
    case systemVolume
    case zoom
    case switchSpaces
    case disabled

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .horizontalScroll: return "Horizontal Scroll"
        case .switchTabs: return "Switch Tabs (⇧⌘[ / ⇧⌘])"
        case .systemVolume: return "System Volume HUD"
        case .zoom: return "Zoom (⌘+ / ⌘-)"
        case .switchSpaces: return "Switch Spaces (⌃← / ⌃→)"
        case .disabled: return "Disabled"
        }
    }
}

/// Per-application behavior override.
public struct AppProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var isBuiltIn: Bool
    /// When true, all mouse interception is bypassed for this app (games, Remote Desktop).
    public var fullPassthrough: Bool
    /// Optional override for Back/Forward navigation mode.
    public var navigationMode: NavigationMode
    /// Optional override for smooth scrolling (nil = inherit global setting).
    public var smoothScrollOverride: Bool?
    /// Optional override for thumb wheel mode (nil = inherit global setting).
    public var thumbWheelModeOverride: ThumbWheelMode?

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        isBuiltIn: Bool = false,
        fullPassthrough: Bool = false,
        navigationMode: NavigationMode = .browserCmdBrackets,
        smoothScrollOverride: Bool? = nil,
        thumbWheelModeOverride: ThumbWheelMode? = nil
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.isBuiltIn = isBuiltIn
        self.fullPassthrough = fullPassthrough
        self.navigationMode = navigationMode
        self.smoothScrollOverride = smoothScrollOverride
        self.thumbWheelModeOverride = thumbWheelModeOverride
    }

    public static var builtInProfiles: [AppProfile] {
        [
            AppProfile(
                bundleIdentifier: "com.apple.finder",
                appName: "Finder",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "com.google.Chrome",
                appName: "Google Chrome",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "company.thebrowser.Browser",
                appName: "Arc",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "com.apple.Preview",
                appName: "Preview",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "com.apple.systempreferences",
                appName: "System Settings",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets
            ),
            AppProfile(
                bundleIdentifier: "com.microsoft.VSCode",
                appName: "VS Code",
                isBuiltIn: true,
                navigationMode: .vsCodeCtrlMinus
            ),
            AppProfile(
                bundleIdentifier: "com.todesktop.230313mzl4w4u92",
                appName: "Cursor",
                isBuiltIn: true,
                navigationMode: .vsCodeCtrlMinus
            ),
            AppProfile(
                bundleIdentifier: "com.apple.dt.Xcode",
                appName: "Xcode",
                isBuiltIn: true,
                navigationMode: .xcodeCtrlCmdArrows
            ),
            AppProfile(
                bundleIdentifier: "com.figma.Desktop",
                appName: "Figma",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets,
                thumbWheelModeOverride: .horizontalScroll
            ),
            AppProfile(
                bundleIdentifier: "com.microsoft.Excel",
                appName: "Microsoft Excel",
                isBuiltIn: true,
                navigationMode: .browserCmdBrackets,
                thumbWheelModeOverride: .horizontalScroll
            ),
            AppProfile(
                bundleIdentifier: "com.microsoft.rdc.macos",
                appName: "Windows App / Remote Desktop",
                isBuiltIn: true,
                fullPassthrough: true,
                navigationMode: .passthrough
            ),
            AppProfile(
                bundleIdentifier: "com.valvesoftware.steam",
                appName: "Steam",
                isBuiltIn: true,
                fullPassthrough: true,
                navigationMode: .passthrough
            )
        ]
    }
}
