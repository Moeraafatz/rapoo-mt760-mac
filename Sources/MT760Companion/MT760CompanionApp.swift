import AppKit
import MT760Core
import SwiftUI

@main
struct MT760CompanionApp: App {
    @StateObject private var coordinator = CompanionCoordinator()

    init() {
        // Run as a menu bar utility (LSUIElement) without Dock clutter.
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(coordinator: coordinator)
                .onAppear {
                    coordinator.refreshDeviceSnapshot()
                }
        } label: {
            menuBarLabel
                .onAppear {
                    coordinator.start()
                }
        }
        .menuBarExtraStyle(.window)

        Window("MT760 Companion Settings", id: "settings") {
            SettingsView(coordinator: coordinator)
                .frame(minWidth: 680, minHeight: 500)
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
