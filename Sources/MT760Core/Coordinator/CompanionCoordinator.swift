import AppKit
import Combine
import CoreGraphics
import Foundation
import UserNotifications

/// Thread-safe snapshot of mutable configuration & active app state for the CGEventTap thread.
private final class TapStateBox {
    private let lock = NSLock()
    private var config: CompanionConfig
    private var activeBundleID: String?

    init(config: CompanionConfig) {
        self.config = config
    }

    func update(config: CompanionConfig) {
        lock.lock()
        self.config = config
        lock.unlock()
    }

    func update(activeBundleID: String?) {
        lock.lock()
        self.activeBundleID = activeBundleID
        lock.unlock()
    }

    func read() -> (config: CompanionConfig, activeBundleID: String?) {
        lock.lock()
        defer { lock.unlock() }
        return (config, activeBundleID)
    }
}

/// Central coordinator binding all MT760Core engines, macOS system services,
/// and SwiftUI state together.
@MainActor
public final class CompanionCoordinator: ObservableObject {
    @Published public var config: CompanionConfig {
        didSet {
            stateBox.update(config: config)
            smoothScrollEngine.updatePreset(config.smoothScrollPreset)
            syncPointerCurve()
            saveConfig()
        }
    }

    @Published public private(set) var deviceSnapshot: DeviceSnapshot = DeviceSnapshot()
    @Published public private(set) var pollingMetrics: PollingMetrics = PollingMetrics()
    @Published public private(set) var activeBundleID: String?
    @Published public private(set) var activeAppName: String = "Desktop"
    @Published public private(set) var isAccessibilityTrusted: Bool = false
    @Published public private(set) var isEventTapRunning: Bool = false
    @Published public private(set) var isSecureInputEnabled: Bool = false
    @Published public private(set) var launchAtLoginEnabled: Bool = false
    @Published public private(set) var launchAtLoginStatus: String = "Off"
    @Published public private(set) var eventLog: [EventLogEntry] = []

    public let configStore: ConfigStore
    private let stateBox: TapStateBox
    private let smoothScrollEngine = SmoothScrollEngine()
    private let thumbWheelEngine = ThumbWheelEngine()
    private let gestureEngine = GestureEngine()
    private let navigationEngine = NavigationEngine()
    private let magicMouseEngine = MagicMouseEngine()
    private let pollingMonitor = PollingMonitor()
    private let deviceMonitor = DeviceMonitor()
    private let pointerCurveManager = PointerCurveManager()
    private let synthesizer = EventSynthesizer()
    private let eventTapManager = EventTapManager()
    private let appProfileObserver = AppProfileObserver()
    private let powerAssertions = PowerAssertions()
    private let launchAtLoginManager = LaunchAtLoginManager()

    private var telemetryTimer: Timer?
    private var deviceTimer: Timer?
    private var lowBatteryNotified: Bool = false
    private var terminateObserver: NSObjectProtocol?
    private var hasStarted: Bool = false

    public init(configStore: ConfigStore = ConfigStore()) {
        self.configStore = configStore
        let loaded = configStore.load()
        self.config = loaded
        self.stateBox = TapStateBox(config: loaded)

        configurePipelines()
    }

    public var activeProfile: AppProfile? {
        config.profile(for: activeBundleID)
    }

    public func start() {
        guard !hasStarted else {
            refreshSystemStatus()
            return
        }
        hasStarted = true
        powerAssertions.begin()

        isAccessibilityTrusted = EventTapManager.isAccessibilityTrusted(prompt: false)
        isSecureInputEnabled = EventTapManager.isSecureInputEnabled()
        refreshLaunchAtLoginStatus()

        appProfileObserver.onAppActivated = { [weak self] bundleID, appName in
            Task { @MainActor in
                self?.handleAppActivated(bundleID: bundleID, appName: appName)
            }
        }
        appProfileObserver.start()

        refreshDeviceSnapshot()
        syncPointerCurve()
        startEventTapIfPossible()
        startTimers()

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.shutdown()
            }
        }

        appendLog(.system, "MT760 Companion started (\(Bundle.main.bundlePath))")
    }

    public func refreshSystemStatus() {
        isAccessibilityTrusted = EventTapManager.isAccessibilityTrusted(prompt: false)
        isSecureInputEnabled = EventTapManager.isSecureInputEnabled()
        refreshLaunchAtLoginStatus()
        if isAccessibilityTrusted && !isEventTapRunning {
            startEventTapIfPossible()
        }
    }

    public func shutdown() {
        telemetryTimer?.invalidate()
        telemetryTimer = nil
        deviceTimer?.invalidate()
        deviceTimer = nil
        eventTapManager.stop()
        smoothScrollEngine.reset()
        appProfileObserver.stop()
        pointerCurveManager.restoreIfNeeded()
        powerAssertions.end()
        isEventTapRunning = false
    }

    public func requestAccessibilityPermission() {
        isAccessibilityTrusted = EventTapManager.isAccessibilityTrusted(prompt: true)
        if isAccessibilityTrusted {
            startEventTapIfPossible()
        }
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func restartEventTap() {
        eventTapManager.stop()
        isAccessibilityTrusted = EventTapManager.isAccessibilityTrusted(prompt: false)
        startEventTapIfPossible()
    }

    public func refreshDeviceSnapshot() {
        let snapshot = deviceMonitor.readSnapshot()
        self.deviceSnapshot = snapshot
        checkLowBatteryNotification(snapshot: snapshot)
    }

    public func refreshLaunchAtLoginStatus() {
        launchAtLoginEnabled = launchAtLoginManager.isEnabled
        launchAtLoginStatus = launchAtLoginManager.statusDescription
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        let ok = launchAtLoginManager.setEnabled(enabled)
        refreshLaunchAtLoginStatus()
        if ok {
            appendLog(.system, enabled ? "Launch at Login enabled" : "Launch at Login disabled")
        } else {
            appendLog(.system, "Launch at Login failed (\(launchAtLoginStatus))")
        }
    }

    public func resetPollingPeak() {
        pollingMonitor.reset()
        pollingMetrics = PollingMetrics()
    }

    public func clearEventLog() {
        eventLog.removeAll()
    }

    public func addProfile(_ profile: AppProfile) {
        if let idx = config.profiles.firstIndex(where: { $0.bundleIdentifier.caseInsensitiveCompare(profile.bundleIdentifier) == .orderedSame }) {
            config.profiles[idx] = profile
        } else {
            config.profiles.append(profile)
        }
    }

    public func removeProfile(id: UUID) {
        config.profiles.removeAll { $0.id == id && !$0.isBuiltIn }
    }

    // MARK: - Private Setup

    private func configurePipelines() {
        smoothScrollEngine.onEmitFrame = { [weak self] frame in
            self?.synthesizer.postTrackpadScroll(frame)
        }

        eventTapManager.onTapReenabled = { [weak self] reason in
            Task { @MainActor in
                self?.appendLog(.system, "CGEventTap auto-reenabled after \(reason)")
            }
        }

        eventTapManager.onEvent = { [weak self] _, type, event in
            guard let self else { return Unmanaged.passUnretained(event) }
            return self.processTapEvent(type: type, event: event)
        }
    }

    private func startEventTapIfPossible() {
        guard isAccessibilityTrusted else {
            isEventTapRunning = false
            return
        }
        let started = eventTapManager.start()
        isEventTapRunning = started
        if started {
            appendLog(.system, "CGEventTap active")
        } else {
            appendLog(.system, "CGEventTap failed to start — re-verify Accessibility permission")
        }
    }

    private func startTimers() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.pollingMetrics = self.pollingMonitor.snapshot(now: CFAbsoluteTimeGetCurrent())
                self.isSecureInputEnabled = EventTapManager.isSecureInputEnabled()
                let trusted = EventTapManager.isAccessibilityTrusted(prompt: false)
                if trusted != self.isAccessibilityTrusted {
                    self.isAccessibilityTrusted = trusted
                    if trusted && !self.isEventTapRunning {
                        self.startEventTapIfPossible()
                    }
                }
            }
        }

        deviceTimer?.invalidate()
        deviceTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDeviceSnapshot()
            }
        }
    }

    private func handleAppActivated(bundleID: String?, appName: String?) {
        activeBundleID = bundleID
        activeAppName = appName ?? "Desktop"
        stateBox.update(activeBundleID: bundleID)
        smoothScrollEngine.reset()
        gestureEngine.reset()
        thumbWheelEngine.reset()
        magicMouseEngine.reset()

        if let profile = config.profile(for: bundleID) {
            appendLog(.profile, "Active: \(profile.appName) (\(profile.fullPassthrough ? "Passthrough" : profile.navigationMode.displayName))")
        }
    }

    private func syncPointerCurve() {
        let shouldEnable = config.isEnabled && config.linearPointerCurveEnabled
        if shouldEnable != pointerCurveManager.isLinearEnabled {
            let ok = pointerCurveManager.setLinearCurve(enabled: shouldEnable)
            if ok {
                appendLog(.system, shouldEnable ? "Linear mouse pointer curve enabled (-1.0)" : "Restored macOS mouse acceleration")
            }
        }
    }

    private func saveConfig() {
        try? configStore.save(config)
    }

    private func checkLowBatteryNotification(snapshot: DeviceSnapshot) {
        guard config.lowBatteryAlertEnabled, let percent = snapshot.batteryPercent else { return }
        if percent <= config.lowBatteryThresholdPercent {
            guard !lowBatteryNotified else { return }
            lowBatteryNotified = true
            sendLowBatteryNotification(percent: percent, productName: snapshot.productName)
        } else if percent >= config.lowBatteryThresholdPercent + 5 {
            lowBatteryNotified = false
        }
    }

    private func sendLowBatteryNotification(percent: Int, productName: String) {
        // UNUserNotificationCenter requires a bundled app context.
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(productName) Battery Low"
            content.body = "Battery is at \(percent)%. Connect USB-C to recharge."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "mt760.lowbattery",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private func appendLog(_ category: EventLogEntry.Category, _ message: String) {
        let entry = EventLogEntry(category: category, message: message)
        eventLog.insert(entry, at: 0)
        if eventLog.count > 120 {
            eventLog.removeLast(eventLog.count - 120)
        }
    }

    nonisolated private func logAsync(_ category: EventLogEntry.Category, _ message: String) {
        Task { @MainActor [weak self] in
            self?.appendLog(category, message)
        }
    }

    // MARK: - High-Priority Event Tap Handler (runs on EventTap thread)

    nonisolated private func processTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let now = CFAbsoluteTimeGetCurrent()

        if type == .mouseMoved || type == .otherMouseDragged || type == .scrollWheel || type == .otherMouseDown {
            pollingMonitor.recordEvent(timestamp: now)
        }

        let (cfg, bundleID) = stateBox.read()
        guard cfg.isEnabled else {
            return Unmanaged.passUnretained(event)
        }

        let profile = cfg.profile(for: bundleID)
        if profile?.fullPassthrough == true {
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .scrollWheel:
            return handleScrollEvent(event, now: now, config: cfg, profile: profile)

        case .otherMouseDown:
            return handleOtherMouseDown(event, now: now, config: cfg, bundleID: bundleID)

        case .otherMouseDragged, .mouseMoved:
            return handlePointerMove(event, config: cfg)

        case .otherMouseUp:
            return handleOtherMouseUp(event, now: now, config: cfg, bundleID: bundleID)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    nonisolated private func handleScrollEvent(
        _ event: CGEvent,
        now: Double,
        config: CompanionConfig,
        profile: AppProfile?
    ) -> Unmanaged<CGEvent>? {
        // Isolate Apple Trackpad & Magic Mouse continuous/gesture scroll events.
        if EventTapManager.isTrackpadOrMagicMouseScroll(event) {
            return Unmanaged.passUnretained(event)
        }

        let rawY = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        var rawX = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        if rawX == 0 {
            let pointX = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
            if pointX != 0 {
                rawX = pointX > 0 ? 1 : -1
            }
        }
        let effectiveSmooth = profile?.smoothScrollOverride ?? config.smoothScrollEnabled

        // Hall-effect side thumb wheel emits discrete horizontal deltas (axis 2).
        if rawX != 0 && rawY == 0 {
            // Magic Mouse: Command + Thumb Wheel -> Pinch-to-Zoom
            if case let .sendKeyCombo(combo, label) = magicMouseEngine.handleZoomScroll(
                delta: Double(rawX),
                flags: event.flags,
                isThumbWheel: true,
                timestamp: now,
                config: config
            ) {
                synthesizer.postKeyCombo(combo)
                logAsync(.thumbWheel, label)
                return nil
            }

            // Magic Mouse: Option + Thumb Wheel -> Interactive Spaces Switching
            if case let .sendKeyCombo(combo, label) = magicMouseEngine.handleOptionThumbSpaces(
                rawDelta: Double(rawX),
                flags: event.flags,
                timestamp: now,
                config: config
            ) {
                synthesizer.postKeyCombo(combo)
                logAsync(.thumbWheel, label)
                return nil
            }

            // Magic Mouse: Rapid Thumb Wheel Flick -> Swipe Between Pages
            if case let .sendKeyCombo(combo, label) = magicMouseEngine.handleRapidThumbPageSwipe(
                rawDelta: Double(rawX),
                timestamp: now,
                config: config
            ) {
                synthesizer.postKeyCombo(combo)
                logAsync(.thumbWheel, label)
                return nil
            }

            let mode = profile?.thumbWheelModeOverride ?? config.thumbWheelMode
            let action = thumbWheelEngine.handleTick(
                rawDelta: Double(rawX),
                timestamp: now,
                mode: mode,
                config: config
            )
            switch action {
            case .ignoreBrush:
                return nil
            case let .horizontalScroll(pixels):
                if effectiveSmooth {
                    smoothScrollEngine.addImpulse(deltaX: pixels, deltaY: 0, preset: config.smoothScrollPreset, now: now)
                } else {
                    synthesizer.postSmoothScroll(deltaX: Int32(pixels.rounded()), deltaY: 0)
                }
                logAsync(.thumbWheel, "Horizontal \(pixels > 0 ? "Right" : "Left") (\(Int(pixels.rounded()))px)")
                return nil
            case let .sendKeyCombo(combo, label):
                synthesizer.postKeyCombo(combo)
                logAsync(.thumbWheel, label)
                return nil
            case let .sendMediaKey(key, label):
                synthesizer.postMediaKey(key)
                logAsync(.thumbWheel, label)
                return nil
            }
        }

        // Standard vertical mouse wheel (axis 1).
        guard rawY != 0 else {
            return Unmanaged.passUnretained(event)
        }

        // Magic Mouse: Control + Scroll -> Pinch-to-Zoom Simulation
        if case let .sendKeyCombo(combo, label) = magicMouseEngine.handleZoomScroll(
            delta: config.invertMouseScrollDirection ? -Double(rawY) : Double(rawY),
            flags: event.flags,
            isThumbWheel: false,
            timestamp: now,
            config: config
        ) {
            synthesizer.postKeyCombo(combo)
            logAsync(.scroll, label)
            return nil
        }

        let directedY = config.invertMouseScrollDirection ? -Double(rawY) : Double(rawY)
        let shiftHeld = event.flags.contains(.maskShift)
        let routeHorizontal = config.shiftScrollHorizontal && shiftHeld

        if effectiveSmooth {
            let pixels = directedY * config.smoothScrollPreset.pixelsPerNotch * config.scrollSpeedMultiplier
            if routeHorizontal {
                smoothScrollEngine.addImpulse(deltaX: pixels, deltaY: 0, preset: config.smoothScrollPreset, now: now)
            } else {
                smoothScrollEngine.addImpulse(deltaX: 0, deltaY: pixels, preset: config.smoothScrollPreset, now: now)
            }
            return nil
        }

        if config.invertMouseScrollDirection || routeHorizontal {
            let stepPx = Int32((directedY * 36.0 * config.scrollSpeedMultiplier).rounded())
            if routeHorizontal {
                synthesizer.postSmoothScroll(deltaX: stepPx, deltaY: 0)
            } else {
                synthesizer.postSmoothScroll(deltaX: 0, deltaY: stepPx)
            }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    nonisolated private func handleOtherMouseDown(
        _ event: CGEvent,
        now: Double,
        config: CompanionConfig,
        bundleID: String?
    ) -> Unmanaged<CGEvent>? {
        let button = event.getIntegerValueField(.mouseEventButtonNumber)

        // Magic Mouse: Option + Middle Drag -> 360° Free-Axis Canvas Panning
        if magicMouseEngine.beginFreeAxisPanIfApplicable(
            buttonNumber: button,
            flags: event.flags,
            location: event.location,
            config: config
        ) {
            logAsync(.gesture, "360° Free-Axis Pan started")
            return nil
        }

        let gestureDecision = gestureEngine.handleButtonDown(
            buttonNumber: button,
            location: event.location,
            timestamp: now,
            config: config
        )
        if gestureDecision == .consume {
            return nil
        }

        let navDecision = navigationEngine.resolve(
            buttonNumber: button,
            activeBundleID: bundleID,
            config: config
        )
        switch navDecision {
        case .passthrough:
            return Unmanaged.passUnretained(event)
        case let .sendKeyCombo(combo, label):
            synthesizer.postKeyCombo(combo)
            logAsync(.button, label)
            return nil
        }
    }

    nonisolated private func handlePointerMove(_ event: CGEvent, config: CompanionConfig) -> Unmanaged<CGEvent>? {
        if magicMouseEngine.isFreeAxisPanning {
            if case let .panCanvas(dx, dy) = magicMouseEngine.updateFreeAxisPan(location: event.location) {
                synthesizer.postSmoothScroll(deltaX: dx, deltaY: dy)
            }
            return nil
        }

        guard gestureEngine.isTrackingGesture else {
            return Unmanaged.passUnretained(event)
        }
        let decision = gestureEngine.handlePointerMove(location: event.location, config: config)
        switch decision {
        case .passthrough:
            return Unmanaged.passUnretained(event)
        case .consume:
            return nil
        case let .trigger(direction, action):
            if let combo = action.keyCombo {
                synthesizer.postKeyCombo(combo)
            }
            logAsync(.gesture, "Drag \(direction.rawValue.capitalized) → \(action.displayName)")
            return nil
        case .replayClick:
            return nil
        }
    }

    nonisolated private func handleOtherMouseUp(
        _ event: CGEvent,
        now: Double,
        config: CompanionConfig,
        bundleID: String?
    ) -> Unmanaged<CGEvent>? {
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        if magicMouseEngine.endFreeAxisPan(buttonNumber: button) {
            synthesizer.postTrackpadScroll(ScrollPhaseFrame(
                deltaX: 0,
                deltaY: 0,
                scrollPhase: SmoothScrollEngine.PhaseValue.ended,
                momentumPhase: SmoothScrollEngine.PhaseValue.momentumNone
            ))
            return nil
        }

        let decision = gestureEngine.handleButtonUp(buttonNumber: button, timestamp: now, config: config)

        switch decision {
        case .consume:
            return nil
        case let .replayClick(replayedButton):
            // Magic Mouse Smart Zoom: Double-click Middle Click toggles Zoom In / 100% Reset.
            if replayedButton == 2 {
                let zoomAction = magicMouseEngine.handleMiddleQuickTap(timestamp: now, config: config)
                switch zoomAction {
                case .smartZoomIn:
                    synthesizer.postKeyCombo(.cmdPlus)
                    synthesizer.postKeyCombo(.cmdPlus)
                    logAsync(.gesture, "Smart Zoom In (Double Middle-Click)")
                    return nil
                case .smartZoomReset:
                    synthesizer.postKeyCombo(.cmdZero)
                    logAsync(.gesture, "Smart Zoom Reset 100% (Double Middle-Click)")
                    return nil
                default:
                    break
                }
            }
            // If the gesture trigger was Back/Forward, route quick tap through smart navigation.
            if replayedButton == 3 || replayedButton == 4 {
                let nav = navigationEngine.resolve(buttonNumber: replayedButton, activeBundleID: bundleID, config: config)
                if case let .sendKeyCombo(combo, label) = nav {
                    synthesizer.postKeyCombo(combo)
                    logAsync(.button, label)
                    return nil
                }
            }
            synthesizer.replayMouseClick(buttonNumber: replayedButton, at: event.location)
            logAsync(.button, "Quick Tap Button \(replayedButton + 1)")
            return nil
        case .passthrough:
            // Suppress matching mouse-up if button-down was intercepted by NavigationEngine.
            if case .sendKeyCombo = navigationEngine.resolve(buttonNumber: button, activeBundleID: bundleID, config: config) {
                return nil
            }
            return Unmanaged.passUnretained(event)
        case .trigger:
            return nil
        }
    }
}
