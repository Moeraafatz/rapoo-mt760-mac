import XCTest
@testable import MT760Core

final class NavigationEngineTests: XCTestCase {
    func testAppAwareBackAndForwardDispatch() {
        let engine = NavigationEngine()
        let config = CompanionConfig()

        // Safari -> ⌘[ / ⌘]
        XCTAssertEqual(
            engine.resolve(buttonNumber: 3, activeBundleID: "com.apple.Safari", config: config),
            .sendKeyCombo(.cmdLeftBracket, label: "Back (⌘[)")
        )
        XCTAssertEqual(
            engine.resolve(buttonNumber: 4, activeBundleID: "com.apple.Safari", config: config),
            .sendKeyCombo(.cmdRightBracket, label: "Forward (⌘])")
        )

        // VS Code -> ⌃- / ⌃⇧-
        XCTAssertEqual(
            engine.resolve(buttonNumber: 3, activeBundleID: "com.microsoft.VSCode", config: config),
            .sendKeyCombo(.ctrlMinus, label: "Back (⌃-)")
        )
        XCTAssertEqual(
            engine.resolve(buttonNumber: 4, activeBundleID: "com.microsoft.VSCode", config: config),
            .sendKeyCombo(.ctrlShiftMinus, label: "Forward (⌃⇧-)")
        )

        // Xcode -> ⌃⌘← / ⌃⌘→
        XCTAssertEqual(
            engine.resolve(buttonNumber: 3, activeBundleID: "com.apple.dt.Xcode", config: config),
            .sendKeyCombo(.ctrlCmdLeft, label: "Back (⌃⌘←)")
        )
        XCTAssertEqual(
            engine.resolve(buttonNumber: 4, activeBundleID: "com.apple.dt.Xcode", config: config),
            .sendKeyCombo(.ctrlCmdRight, label: "Forward (⌃⌘→)")
        )

        // Steam & Remote Desktop -> Passthrough
        XCTAssertEqual(
            engine.resolve(buttonNumber: 3, activeBundleID: "com.valvesoftware.steam", config: config),
            .passthrough
        )
        XCTAssertEqual(
            engine.resolve(buttonNumber: 4, activeBundleID: "com.microsoft.rdc.macos", config: config),
            .passthrough
        )
    }
}
