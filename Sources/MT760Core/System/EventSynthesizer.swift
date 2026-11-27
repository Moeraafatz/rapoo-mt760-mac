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

    /// Posts a smooth pixel-level scroll event (vertical and/or horizontal).
    public func postSmoothScroll(deltaX: Int32, deltaY: Int32) {
        guard deltaX != 0 || deltaY != 0 else { return }
        guard let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: deltaY,
            wheel2: deltaX,
            wheel3: 0
        ) else { return }

        event.setIntegerValueField(.eventSourceUserData, value: RapooHardware.syntheticEventTag)
        event.post(tap: .cghidEventTap)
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
