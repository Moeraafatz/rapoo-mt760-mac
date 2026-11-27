import CoreGraphics
import Foundation

/// Virtual key codes and modifier flags for macOS keyboard shortcuts.
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt16
    public var command: Bool
    public var control: Bool
    public var option: Bool
    public var shift: Bool

    public init(
        keyCode: UInt16,
        command: Bool = false,
        control: Bool = false,
        option: Bool = false,
        shift: Bool = false
    ) {
        self.keyCode = keyCode
        self.command = command
        self.control = control
        self.option = option
        self.shift = shift
    }

    public var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if command { flags.insert(.maskCommand) }
        if control { flags.insert(.maskControl) }
        if option { flags.insert(.maskAlternate) }
        if shift { flags.insert(.maskShift) }
        return flags
    }

    // MARK: - Standard macOS Keycodes
    public enum KeyCode {
        public static let d: UInt16 = 0x02             // D
        public static let zero: UInt16 = 0x1D          // 0
        public static let leftBracket: UInt16 = 0x21   // [
        public static let rightBracket: UInt16 = 0x1E  // ]
        public static let minus: UInt16 = 0x1B         // -
        public static let equal: UInt16 = 0x18         // = / +
        public static let tab: UInt16 = 0x30
        public static let space: UInt16 = 0x31
        public static let f11: UInt16 = 0x67
        public static let f4: UInt16 = 0x76
        public static let leftArrow: UInt16 = 0x7B
        public static let rightArrow: UInt16 = 0x7C
        public static let downArrow: UInt16 = 0x7D
        public static let upArrow: UInt16 = 0x7E
    }

    // MARK: - Common Shortcut Presets
    public static let cmdLeftBracket = KeyCombo(keyCode: KeyCode.leftBracket, command: true)
    public static let cmdRightBracket = KeyCombo(keyCode: KeyCode.rightBracket, command: true)

    public static let ctrlMinus = KeyCombo(keyCode: KeyCode.minus, control: true)
    public static let ctrlShiftMinus = KeyCombo(keyCode: KeyCode.minus, control: true, shift: true)

    public static let ctrlCmdLeft = KeyCombo(keyCode: KeyCode.leftArrow, command: true, control: true)
    public static let ctrlCmdRight = KeyCombo(keyCode: KeyCode.rightArrow, command: true, control: true)

    public static let cmdShiftLeftBracket = KeyCombo(keyCode: KeyCode.leftBracket, command: true, shift: true)
    public static let cmdShiftRightBracket = KeyCombo(keyCode: KeyCode.rightBracket, command: true, shift: true)

    public static let cmdPlus = KeyCombo(keyCode: KeyCode.equal, command: true)
    public static let cmdMinus = KeyCombo(keyCode: KeyCode.minus, command: true)
    public static let cmdZero = KeyCombo(keyCode: KeyCode.zero, command: true)

    public static let dictionaryLookup = KeyCombo(keyCode: KeyCode.d, command: true, control: true)
    public static let quickLook = KeyCombo(keyCode: KeyCode.space)
    public static let showDesktop = KeyCombo(keyCode: KeyCode.f11)
    public static let launchpad = KeyCombo(keyCode: KeyCode.f4)

    public static let missionControl = KeyCombo(keyCode: KeyCode.upArrow, control: true)
    public static let appExpose = KeyCombo(keyCode: KeyCode.downArrow, control: true)
    public static let previousSpace = KeyCombo(keyCode: KeyCode.leftArrow, control: true)
    public static let nextSpace = KeyCombo(keyCode: KeyCode.rightArrow, control: true)
}

/// System-defined media key constants (IOKit/hidsystem/ev_keymap.h).
public enum MediaKey: Int32, Sendable {
    case volumeUp = 0      // NX_KEYTYPE_SOUND_UP
    case volumeDown = 1    // NX_KEYTYPE_SOUND_DOWN
    case mute = 7          // NX_KEYTYPE_MUTE
}
