import ApplicationServices
import Carbon
import CoreGraphics
import Foundation

/// Low-level `CGEventTap` controller hardened for macOS 27.2.1:
/// - Immediately passes through synthetic events tagged with `RapooHardware.syntheticEventTag`.
/// - Isolates Apple Trackpad / Magic Mouse scroll events by bypassing events where
///   `kCGScrollWheelEventIsContinuous` (88) != 0, `scrollPhase` (99) != 0, or `momentumPhase` (123) != 0.
/// - Immediately re-enables the tap on `.tapDisabledByTimeout` and `.tapDisabledByUserInput`.
/// - Exposes Accessibility TCC and Secure Input (`Carbon.IsSecureEventInputEnabled()`) checks.
public final class EventTapManager {
    public typealias EventHandler = (_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?
    private let lock = NSLock()

    public var onEvent: EventHandler?
    public var onTapReenabled: ((_ reason: String) -> Void)?

    public private(set) var isRunning: Bool = false

    // Raw CGEventField indices for Apple Trackpad / Magic Mouse isolation.
    private static let isContinuousField = CGEventField(rawValue: 88)!
    private static let scrollPhaseField = CGEventField(rawValue: 99)!
    private static let momentumPhaseField = CGEventField(rawValue: 123)!

    public init() {}

    deinit {
        stop()
    }

    // MARK: - System Permission & Security Checks

    public static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public static func isSecureInputEnabled() -> Bool {
        IsSecureEventInputEnabled()
    }

    /// Returns true if a scroll event originated from an Apple Trackpad or Magic Mouse
    /// (continuous/gesture scroll) rather than a discrete mouse wheel.
    public static func isTrackpadOrMagicMouseScroll(_ event: CGEvent) -> Bool {
        let isContinuous = event.getIntegerValueField(isContinuousField) != 0
        let scrollPhase = event.getIntegerValueField(scrollPhaseField) != 0
        let momentumPhase = event.getIntegerValueField(momentumPhaseField) != 0
        return isContinuous || scrollPhase || momentumPhase
    }

    /// Returns true if the event was synthesized by MT760 Companion.
    public static func isSyntheticSelfEvent(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == RapooHardware.syntheticEventTag
    }

    // MARK: - Lifecycle

    @discardableResult
    public func start() -> Bool {
        lock.lock()
        if isRunning {
            lock.unlock()
            return true
        }
        lock.unlock()

        guard Self.isAccessibilityTrusted(prompt: false) else {
            return false
        }

        let mask: CGEventMask =
            (1 << CGEventType.scrollWheel.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<EventTapManager>.fromOpaque(userInfo).takeUnretainedValue()
            return manager.handleCallback(proxy: proxy, type: type, event: event)
        }

        // Prefer .cghidEventTap, falling back to .cgSessionEventTap if macOS restricts HID tap.
        let createdTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        )

        guard let tap = createdTap else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        guard let source else {
            CFMachPortInvalidate(tap)
            return false
        }

        lock.lock()
        self.eventTap = tap
        self.runLoopSource = source
        self.isRunning = true
        lock.unlock()

        let thread = Thread { [weak self] in
            guard let self else { return }
            let rl = CFRunLoopGetCurrent()
            self.lock.lock()
            self.tapRunLoop = rl
            self.lock.unlock()

            CFRunLoopAddSource(rl, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "com.mt760companion.eventtap"
        thread.qualityOfService = .userInteractive
        self.tapThread = thread
        thread.start()

        return true
    }

    public func stop() {
        lock.lock()
        let tap = eventTap
        let source = runLoopSource
        let rl = tapRunLoop
        eventTap = nil
        runLoopSource = nil
        tapRunLoop = nil
        tapThread = nil
        isRunning = false
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let rl, let source {
            CFRunLoopRemoveSource(rl, source, .commonModes)
            CFRunLoopStop(rl)
        }
    }

    // MARK: - Callback

    private func handleCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            lock.unlock()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            let reason = (type == .tapDisabledByTimeout) ? "timeout" : "user input"
            onTapReenabled?(reason)
            return Unmanaged.passUnretained(event)
        }

        if Self.isSyntheticSelfEvent(event) {
            return Unmanaged.passUnretained(event)
        }

        if let handler = onEvent {
            return handler(proxy, type, event)
        }
        return Unmanaged.passUnretained(event)
    }
}
