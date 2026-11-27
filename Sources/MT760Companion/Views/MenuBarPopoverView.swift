import AppKit
import MT760Core
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: CompanionCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            Divider()

            if !coordinator.isAccessibilityTrusted {
                accessibilityBanner
            }

            if coordinator.isSecureInputEnabled {
                secureInputBanner
            }

            quickControlsSection
            Divider()
            statusFooter
            Divider()
            actionButtons
        }
        .padding(14)
        .frame(width: 310)
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "computermouse.fill")
                .font(.title2)
                .foregroundStyle(coordinator.deviceSnapshot.isConnected ? Color.accentColor : Color.secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(coordinator.deviceSnapshot.productName)
                    .font(.headline)
                    .lineLimit(1)
                Text(coordinator.deviceSnapshot.isConnected ? coordinator.deviceSnapshot.transport : "Waiting for Rapoo MT760…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let battery = coordinator.deviceSnapshot.batteryPercent {
                HStack(spacing: 4) {
                    Image(systemName: batteryIconName(for: battery))
                        .foregroundStyle(battery <= coordinator.config.lowBatteryThresholdPercent ? .red : .green)
                    Text("\(battery)%")
                        .font(.callout.monospacedDigit().weight(.semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.quaternary, in: Capsule())
            }
        }
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Accessibility Permission Required", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.bold())
                .foregroundStyle(.orange)
            Text("If already toggled ON after an update, select MT760 Companion in Accessibility, click (−) to remove it, then (+) to re-add from /Applications.")
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack {
                Button("Grant Access") {
                    coordinator.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Open Settings") {
                    coordinator.openAccessibilitySettings()
                }
                .controlSize(.small)

                Button("Re-check") {
                    coordinator.refreshSystemStatus()
                }
                .controlSize(.small)
            }
        }
        .padding(8)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var secureInputBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(.yellow)
            Text("Secure Input active — keyboard shortcuts may be paused by macOS.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var quickControlsSection: some View {
        VStack(spacing: 8) {
            Toggle("MT760 Companion Active", isOn: $coordinator.config.isEnabled)
            Toggle("Smooth Scrolling (\(coordinator.config.smoothScrollPreset.displayName))", isOn: $coordinator.config.smoothScrollEnabled)
                .disabled(!coordinator.config.isEnabled)
            Toggle("Invert Mouse Wheel Only", isOn: $coordinator.config.invertMouseScrollDirection)
                .disabled(!coordinator.config.isEnabled)
            Toggle("Linear Pointer Curve (No Accel)", isOn: $coordinator.config.linearPointerCurveEnabled)
                .disabled(!coordinator.config.isEnabled)
            Toggle("Launch at Login", isOn: Binding(
                get: { coordinator.launchAtLoginEnabled },
                set: { coordinator.setLaunchAtLogin($0) }
            ))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private var statusFooter: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Active App")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(coordinator.activeAppName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Polling")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(coordinator.pollingMetrics.currentHz > 0
                     ? String(format: "%.0f Hz", coordinator.pollingMetrics.currentHz)
                     : "Idle")
                    .font(.caption.monospacedDigit().weight(.medium))
            }
        }
    }

    private var actionButtons: some View {
        HStack {
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            } label: {
                Label("Settings & Diagnostics…", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("Quit") {
                coordinator.shutdown()
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .font(.caption)
        }
    }

    private func batteryIconName(for percent: Int) -> String {
        switch percent {
        case 85...100: return "battery.100percent"
        case 60..<85: return "battery.75percent"
        case 35..<60: return "battery.50percent"
        case 15..<35: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}
