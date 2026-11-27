import AppKit
import CoreGraphics
import Foundation

/// Posts synthetic macOS keyboard, scroll, mouse-click, and media-key events.
/// Every CGEvent is tagged with `RapooHardware.syntheticEventTag` in `.eventSourceUserData`
/// so `EventTapManager` immediately passes it through without feedback loops.
public final class EventSynthesizer {
    private let source: CGEventSource?

    public init() {
        self.source = CGEventSource(stateID: .hidSystemState)
    }

    // Raw CGEventField indices for authentic macOS Trackpad continuous & phase scroll events.
    private static let isContinuousField = CGEventField(rawValue: 88)!
    private static let scrollPhaseField = CGEventField(rawValue: 99)!
    private static let momentumPhaseField = CGEventField(rawValue: 123)!

    /// Posts a MacBook Trackpad-identical continuous pixel scroll frame with native
    /// `scrollPhase`, `momentumPhase`, and exact sub-pixel fixed-point precision.
    /// Posted to `.cgSessionEventTap` so macOS HID mouse-wheel acceleration never
    /// distorts our VSync-locked smooth curve.
    public func postTrackpadScroll(_ frame: ScrollPhaseFrame) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: frame.deltaY,
            wheel2: frame.deltaX,
            wheel3: 0
        ) else { return }

        // Mark as continuous trackpad-style scroll.
        // CoreGraphics fixed-point delta is in 1/10th point units (verified on macOS 27.2.1).
        event.setIntegerValueField(Self.isContinuousField, value: 1)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(frame.deltaY))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(frame.deltaX))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: frame.preciseDeltaY / 10.0)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: frame.preciseDeltaX / 10.0)
        event.setIntegerValueField(Self.scrollPhaseField, value: frame.scrollPhase)
        event.setIntegerValueField(Self.momentumPhaseField, value: frame.momentumPhase)
        event.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)

        event.post(tap: .cgSessionEventTap)
    }

    /// Posts a smooth pixel-level scroll event (vertical and/or horizontal).
    public func postSmoothScroll(deltaX: Int32, deltaY: Int32) {
        guard deltaX != 0 || deltaY != 0 else { return }
        postTrackpadScroll(ScrollPhaseFrame(
            deltaX: deltaX,
            deltaY: deltaY,
            scrollPhase: SmoothScrollEngine.PhaseValue.changed,
            momentumPhase: SmoothScrollEngine.PhaseValue.momentumNone
        ))
    }

    /// Posts a keyboard shortcut (keyDown + keyUp) with modifiers.
    public func postKeyCombo(_ combo: KeyCombo) {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: false) else {
            return
        }

        let flags = combo.cgEventFlags
        down.flags = flags
        up.flags = flags
        down.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Posts a system-defined media key event (triggers native macOS Volume HUD).
    public func postMediaKey(_ key: MediaKey) {
        let keyCode = Int(key.rawValue)
        for isDown in [true, false] {
            let flags = isDown ? 0x0A : 0x0B
            let data1 = (keyCode << 16) | (flags << 8)
            let modifierFlags = NSEvent.ModifierFlags(rawValue: UInt(flags << 8))
            if let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: modifierFlags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cgEvent = nsEvent.cgEvent {
                cgEvent.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)
                cgEvent.post(tap: .cghidEventTap)
            }
        }
    }

    /// Replays a normal mouse button click (e.g. quick Middle / Back / Forward tap).
    public func replayMouseClick(buttonNumber: Int64, at location: CGPoint) {
        guard let button = CGMouseButton(rawValue: UInt32(buttonNumber)),
              let down = CGEvent(mouseEventSource: source, mouseType: .otherMouseDown, mouseCursorPosition: location, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: .otherMouseUp, mouseCursorPosition: location, mouseButton: button) else {
            return
        }

        down.setIntegerValueField(.mouseEventButtonNumber, value: buttonNumber)
        up.setIntegerValueField(.mouseEventButtonNumber, value: buttonNumber)
        down.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
