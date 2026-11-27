import MT760Core
import SwiftUI

struct SettingsView: View {
    @ObservedObject var coordinator: CompanionCoordinator
    @State private var newBundleID: String = ""
    @State private var newAppName: String = ""
    @State private var newNavMode: NavigationMode = .browserCmdBrackets
    @State private var newPassthrough: Bool = false

    var body: some View {
        TabView {
            scrollingTab
                .tabItem { Label("Scrolling", systemImage: "scroll") }

            thumbWheelTab
                .tabItem { Label("Thumb Wheel", systemImage: "dial.medium") }

            buttonsAndGesturesTab
                .tabItem { Label("Buttons & Gestures", systemImage: "hand.draw") }

            magicMouseTab
                .tabItem { Label("Magic Mouse", systemImage: "sparkles") }

            profilesTab
                .tabItem { Label("App Profiles", systemImage: "app.badge.checkmark") }

            pointerAndPowerTab
                .tabItem { Label("Pointer & Power", systemImage: "cursorarrow.motionlines") }

            DiagnosticsView(coordinator: coordinator)
                .tabItem { Label("Diagnostics", systemImage: "waveform.path.ecg") }
        }
        .padding(16)
    }

    // MARK: - Scrolling Tab

    private var scrollingTab: some View {
        Form {
            Section("60Hz / 120Hz ProMotion Smooth Scrolling") {
                Toggle("Enable Smooth Scrolling", isOn: $coordinator.config.smoothScrollEnabled)

                Picker("Feel Preset", selection: $coordinator.config.smoothScrollPreset) {
                    ForEach(SmoothScrollPreset.allCases) { preset in
                        Text("\(preset.displayName) — \(preset.subtitle)").tag(preset)
                    }
                }
                .disabled(!coordinator.config.smoothScrollEnabled)

                HStack {
                    Text("Scroll Speed")
                    Slider(value: $coordinator.config.scrollSpeedMultiplier, in: 0.4...2.5, step: 0.1)
                    Text(String(format: "%.1fx", coordinator.config.scrollSpeedMultiplier))
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                }
            }

            Section("Direction & Modifiers") {
                Toggle("Invert Mouse Scroll Direction (Trackpad Untouched)", isOn: $coordinator.config.invertMouseScrollDirection)
                Toggle("Shift + Scroll for Horizontal Scrolling", isOn: $coordinator.config.shiftScrollHorizontal)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Thumb Wheel Tab

    private var thumbWheelTab: some View {
        Form {
            Section("Hall-Effect Side Thumb Wheel") {
                Picker("Default Action", selection: $coordinator.config.thumbWheelMode) {
                    ForEach(ThumbWheelMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Toggle("Invert Thumb Wheel Direction", isOn: $coordinator.config.thumbWheelInvert)

                HStack {
                    Text("Horizontal Speed")
                    Slider(value: $coordinator.config.thumbWheelSpeed, in: 0.4...2.5, step: 0.1)
                    Text(String(format: "%.1fx", coordinator.config.thumbWheelSpeed))
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                }
                .disabled(coordinator.config.thumbWheelMode != .horizontalScroll)
            }

            Section("Accidental-Brush Guard") {
                Toggle("Ignore Stray Thumb Brushes Near Back/Forward", isOn: $coordinator.config.thumbWheelBrushGuardEnabled)

                HStack {
                    Text("Confirmation Window")
                    Slider(value: $coordinator.config.thumbWheelBrushGuardWindowMs, in: 80...350, step: 10)
                    Text("\(Int(coordinator.config.thumbWheelBrushGuardWindowMs)) ms")
                        .monospacedDigit()
                        .frame(width: 58, alignment: .trailing)
                }
                .disabled(!coordinator.config.thumbWheelBrushGuardEnabled)

                Stepper(
                    "Minimum Ticks to Engage: \(coordinator.config.thumbWheelBrushGuardMinTicks)",
                    value: $coordinator.config.thumbWheelBrushGuardMinTicks,
                    in: 2...5
                )
                .disabled(!coordinator.config.thumbWheelBrushGuardEnabled)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Buttons & Gestures Tab

    private var buttonsAndGesturesTab: some View {
        Form {
            Section("Smart Universal Back & Forward (Buttons 4 & 5)") {
                Toggle("Enable App-Aware Back & Forward", isOn: $coordinator.config.smartNavigationEnabled)

                Picker("Fallback Mode (Unlisted Apps)", selection: $coordinator.config.defaultNavigationMode) {
                    ForEach(NavigationMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .disabled(!coordinator.config.smartNavigationEnabled)
            }

            Section("4-Way Click-and-Drag Gestures") {
                Toggle("Enable Click-and-Drag Gestures", isOn: $coordinator.config.gesturesEnabled)

                Picker("Trigger Button", selection: $coordinator.config.gestureTriggerButton) {
                    ForEach(GestureTriggerButton.allCases) { btn in
                        Text(btn.displayName).tag(btn)
                    }
                }
                .disabled(!coordinator.config.gesturesEnabled)

                HStack {
                    Text("Drag Threshold")
                    Slider(value: $coordinator.config.gestureDragThresholdPx, in: 16...96, step: 4)
                    Text("\(Int(coordinator.config.gestureDragThresholdPx)) px")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
                .disabled(!coordinator.config.gesturesEnabled)

                Picker("Drag Up", selection: $coordinator.config.gestureUpAction) {
                    ForEach(GestureAction.allCases) { Text($0.displayName).tag($0) }
                }
                .disabled(!coordinator.config.gesturesEnabled)

                Picker("Drag Down", selection: $coordinator.config.gestureDownAction) {
                    ForEach(GestureAction.allCases) { Text($0.displayName).tag($0) }
                }
                .disabled(!coordinator.config.gesturesEnabled)

                Picker("Drag Left", selection: $coordinator.config.gestureLeftAction) {
                    ForEach(GestureAction.allCases) { Text($0.displayName).tag($0) }
                }
                .disabled(!coordinator.config.gesturesEnabled)

                Picker("Drag Right", selection: $coordinator.config.gestureRightAction) {
                    ForEach(GestureAction.allCases) { Text($0.displayName).tag($0) }
                }
                .disabled(!coordinator.config.gesturesEnabled)
            }

            Section("Middle-Click Anti-Bounce") {
                HStack {
                    Text("Debounce Window")
                    Slider(value: $coordinator.config.middleClickAntiBounceMs, in: 0...120, step: 5)
                    Text("\(Int(coordinator.config.middleClickAntiBounceMs)) ms")
                        .monospacedDigit()
                        .frame(width: 52, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Magic Mouse Tab

    private var magicMouseTab: some View {
        Form {
            Section("Apple Magic Mouse Gestures & Interactions") {
                Toggle("Smart Zoom (Double-Click Middle Click)", isOn: $coordinator.config.magicSmartZoomEnabled)
                Text("Double-clicking Middle Click zooms in on web pages, PDFs, and documents; double-clicking again snaps back to 100%.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Pinch-to-Zoom (⌃ + Scroll or ⌘ + Thumb Wheel)", isOn: $coordinator.config.magicPinchZoomEnabled)
                Text("Hold Control while scrolling the main wheel, or hold Command while rolling the side thumb wheel, to smoothly zoom in/out.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Switch Spaces (⌥ + Side Thumb Wheel)", isOn: $coordinator.config.magicOptionThumbSpacesEnabled)
                Text("Hold Option while rolling the Hall-effect side wheel to switch between full-screen macOS Spaces.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Swipe Between Pages (Rapid Thumb Wheel Flick)", isOn: $coordinator.config.magicSwipeBetweenPagesEnabled)
                Text("A fast 3-tick flick on the side thumb wheel navigates Back/Forward while normal rolls keep horizontal scrolling.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("360° Free-Axis Canvas Panning (⌥ + Middle Drag)", isOn: $coordinator.config.magicFreeAxisPanEnabled)
                Text("Hold Option + Middle Click and drag in any diagonal direction to pan smoothly in Figma, Maps, Preview, and canvases.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - App Profiles Tab

    private var profilesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            List {
                ForEach($coordinator.config.profiles) { $profile in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.appName)
                                .font(.headline)
                            Text(profile.bundleIdentifier)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("Passthrough", isOn: $profile.fullPassthrough)
                            .toggleStyle(.checkbox)
                            .controlSize(.small)

                        Picker("", selection: $profile.navigationMode) {
                            ForEach(NavigationMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                        .disabled(profile.fullPassthrough)

                        if !profile.isBuiltIn {
                            Button(role: .destructive) {
                                coordinator.removeProfile(id: profile.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .frame(minHeight: 260)

            GroupBox("Add Custom App Profile") {
                HStack(spacing: 8) {
                    TextField("App Name", text: $newAppName)
                        .frame(width: 120)
                    TextField("Bundle ID (e.g. com.apple.Notes)", text: $newBundleID)
                    Picker("", selection: $newNavMode) {
                        ForEach(NavigationMode.allCases) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    Toggle("Passthrough", isOn: $newPassthrough)
                        .toggleStyle(.checkbox)
                    Button("Add") {
                        let trimmedID = newBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedName = newAppName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmedID.isEmpty else { return }
                        coordinator.addProfile(
                            AppProfile(
                                bundleIdentifier: trimmedID,
                                appName: trimmedName.isEmpty ? trimmedID : trimmedName,
                                isBuiltIn: false,
                                fullPassthrough: newPassthrough,
                                navigationMode: newNavMode
                            )
                        )
                        newBundleID = ""
                        newAppName = ""
                        newPassthrough = false
                    }
                    .disabled(newBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Pointer & Power Tab

    private var pointerAndPowerTab: some View {
        Form {
            Section("Mouse-Only Linear Pointer Curve") {
                Toggle("Disable macOS Mouse Acceleration (Linear 1:1)", isOn: $coordinator.config.linearPointerCurveEnabled)
                Text("Applies kIOHIDMouseAccelerationType = -1.0 without touching MacBook Trackpad acceleration. Restores your original macOS acceleration automatically when toggled off or when quitting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup & Login") {
                Toggle("Launch MT760 Companion Automatically at Login", isOn: Binding(
                    get: { coordinator.launchAtLoginEnabled },
                    set: { coordinator.setLaunchAtLogin($0) }
                ))
                Text("Status: \(coordinator.launchAtLoginStatus) (uses native macOS SMAppService).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Bluetooth Battery & Alerts") {
                Toggle("Show Battery Percentage in Menu Bar", isOn: $coordinator.config.showBatteryInMenuBar)
                Toggle("Notify on Low Battery", isOn: $coordinator.config.lowBatteryAlertEnabled)
                Stepper(
                    "Low Battery Threshold: \(coordinator.config.lowBatteryThresholdPercent)%",
                    value: $coordinator.config.lowBatteryThresholdPercent,
                    in: 5...40,
                    step: 5
                )
                .disabled(!coordinator.config.lowBatteryAlertEnabled)
            }
        }
        .formStyle(.grouped)
    }
}
