# MT760 Companion for macOS

Native Swift + SwiftUI macOS menu bar companion for the **Rapoo MT760 Mini** (and compatible **MT760L** / **MT760 Pro**) over Bluetooth 5.0, built for **macOS 14+** and verified on **macOS 27.2.1 (Golden Gate)**.

## Why MT760 Companion?

Rapoo's official driver (`RAPOO A HUB`) does not detect or remap the MT760 series over Bluetooth on macOS. **MT760 Companion** runs natively in the menu bar with zero background bloat and unlocks full hardware capabilities over BLE:

- **Smart Universal Back & Forward (Buttons 4 & 5):** App-aware shortcut dispatch (`⌘[`/`⌘]` for Safari, Chrome, Arc, Finder, Preview, System Settings; `⌃-`/`⌃⇧-` for VS Code & Cursor; `⌃⌘←`/`⌃⌘→` for Xcode; native passthrough for games and Remote Desktop).
- **60Hz / 120Hz ProMotion Smooth Scrolling:** Frame-rate-independent exponential smoothing synced to `NSScreen.maximumFramesPerSecond`, with **Crisp / Balanced / Fluid / Linear** presets, instant direction reversal, `Shift + Scroll` horizontal scrolling, and 0% idle CPU timer suspension.
- **Independent Mouse Scroll Direction:** Invert mouse wheel scrolling without changing MacBook Trackpad Natural Scrolling.
- **Hall-Effect Side Thumb Wheel Controls:** Smooth horizontal scrolling, independent speed & invert, **Accidental-Brush Guard** (confirmation window that ignores stray thumb brushes near Back/Forward), and remappable modes (**Horizontal Scroll**, **Switch Tabs**, **System Volume HUD**, **Zoom**, **Switch Spaces**).
- **4-Way Click-and-Drag Gestures:** Hold Middle Click (or Back/Forward) and drag Up/Down/Left/Right for Mission Control, App Exposé, and Previous/Next Space. Quick taps cleanly replay normal clicks, with a middle-click anti-bounce filter.
- **Per-App Profiles & Passthrough:** Automatic switching via `NSWorkspace.didActivateApplicationNotification` with built-in profiles (Finder, Safari, Chrome, Arc, VS Code, Cursor, Xcode, Figma, Excel, Remote Desktop, Steam) plus custom profile editing.
- **Mouse-Only Linear Pointer Curve:** Disables mouse acceleration (`kIOHIDMouseAccelerationType = -1.0`) without touching Trackpad acceleration, restoring your original macOS setting on toggle-off or quit.
- **Bluetooth Battery & Diagnostics:** Live BLE battery percentage (via IOKit Power Sources & IORegistry) with low-battery alerts, live polling-rate (Hz) & jitter monitor, Secure Input detection, and live event log.

## Hardware & Bluetooth Notes

- Verified against live **Rapoo MT760 Mini** (`Rapoo BT Mouse`, VendorID `0x24AE`, ProductID `0x4500`, `Bluetooth Low Energy`, `ReportInterval = 8000 µs` / 125 Hz).
- **Bluetooth Polling:** Hardware caps BLE polling at 125 Hz (macOS typically negotiates 66–125 Hz). Use the 2.4GHz receiver if you need 1000 Hz.
- **Auto-Sleep:** Firmware enforces a 10-minute auto-sleep with a ~2s Bluetooth wake delay.

## Build & Package Locally

```bash
# Run unit tests
swift test

# Build release .app bundle (dist/MT760 Companion.app)
./scripts/build-app.sh

# Package .dmg installer (dist/MT760-Companion-*.dmg)
./scripts/create-dmg.sh
```

## macOS Accessibility Permission (TCC)

MT760 Companion requires **System Settings → Privacy & Security → Accessibility** to intercept and synthesize mouse events via `CGEventTap`.

> **macOS 27 Note:** When rebuilding locally with ad-hoc signing (`codesign --sign -`), macOS 27 invalidates the previous TCC entry. If events stop working after a rebuild, remove (`−`) **MT760 Companion** from **Privacy & Security → Accessibility**, re-add it, and restart the app.

## License

MIT — see [LICENSE](LICENSE).
