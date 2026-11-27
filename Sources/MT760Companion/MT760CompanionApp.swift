import AppKit
import MT760Core
import SwiftUI

@main
struct MT760CompanionApp: App {
    @StateObject private var coordinator: CompanionCoordinator

    init() {
        // Run as a menu bar utility (LSUIElement) without Dock clutter.
        NSApplication.shared.setActivationPolicy(.accessory)

        let coord = CompanionCoordinator()
        _coordinator = StateObject(wrappedValue: coord)

        // Start immediately on the MainActor — do NOT rely on MenuBarExtra label.onAppear,
        // which does not reliably fire on macOS 14–27.
        Task { @MainActor in
            coord.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(coordinator: coordinator)
                .onAppear {
                    coordinator.start()
                    coordinator.refreshDeviceSnapshot()
                    coordinator.refreshSystemStatus()
                }
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)

        Window("MT760 Companion Settings", id: "settings") {
            SettingsView(coordinator: coordinator)
                .frame(minWidth: 680, minHeight: 500)
                .onAppear {
                    coordinator.start()
                    coordinator.refreshSystemStatus()
                }
        }
        .windowResizability(.contentSize)
    }

    @ViewBuilder
    private var menuBarLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: coordinator.config.isEnabled ? "computermouse.fill" : "computermouse")
            if coordinator.config.showBatteryInMenuBar,
               let percent = coordinator.deviceSnapshot.batteryPercent {
                Text("\(percent)%")
                    .font(.caption2.monospacedDigit())
            }
        }
    }
}
