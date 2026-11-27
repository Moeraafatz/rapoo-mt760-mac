import MT760Core
import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var coordinator: CompanionCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                hardwareCard
                pollingCard
            }

            systemStatusCard
            eventLogCard
        }
    }

    private var hardwareCard: some View {
        GroupBox("Connected Hardware") {
            VStack(alignment: .leading, spacing: 6) {
                row("Device", coordinator.deviceSnapshot.productName)
                row("Status", coordinator.deviceSnapshot.isConnected ? "Connected" : "Not Detected")
                row("Transport", coordinator.deviceSnapshot.transport)
                if let vid = coordinator.deviceSnapshot.vendorID, let pid = coordinator.deviceSnapshot.productID {
                    row("VID / PID", String(format: "0x%04X / 0x%04X", vid, pid))
                }
                if let battery = coordinator.deviceSnapshot.batteryPercent {
                    row("Battery", "\(battery)% (\(coordinator.deviceSnapshot.batterySource ?? "IOKit"))")
                } else {
                    row("Battery", "Unavailable")
                }
                if let nominal = coordinator.deviceSnapshot.nominalPollingHz {
                    row("Nominal Poll", "\(nominal) Hz")
                }
                Button("Refresh Hardware") {
                    coordinator.refreshDeviceSnapshot()
                }
                .controlSize(.small)
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var pollingCard: some View {
        GroupBox("Live Polling & Jitter") {
            VStack(alignment: .leading, spacing: 6) {
                row("Current Rate", String(format: "%.1f Hz", coordinator.pollingMetrics.currentHz))
                row("Peak Rate", String(format: "%.1f Hz", coordinator.pollingMetrics.peakHz))
                row("Avg Interval", String(format: "%.2f ms", coordinator.pollingMetrics.averageIntervalMs))
                row("Jitter (σ)", String(format: "%.2f ms", coordinator.pollingMetrics.jitterMs))
                row("Samples (1s)", "\(coordinator.pollingMetrics.sampleCount)")
                Button("Reset Peak") {
                    coordinator.resetPollingPeak()
                }
                .controlSize(.small)
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var systemStatusCard: some View {
        GroupBox("macOS 27 Security & Event Tap") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 16) {
                    statusBadge(
                        title: "Accessibility TCC",
                        ok: coordinator.isAccessibilityTrusted,
                        okLabel: "Trusted",
                        badLabel: "Not Trusted"
                    )
                    statusBadge(
                        title: "CGEventTap",
                        ok: coordinator.isEventTapRunning,
                        okLabel: "Running",
                        badLabel: "Stopped"
                    )
                    statusBadge(
                        title: "Secure Input",
                        ok: !coordinator.isSecureInputEnabled,
                        okLabel: "Clear",
                        badLabel: "Active (Blocked)"
                    )
                    Spacer()
                    Button("Restart Tap") {
                        coordinator.restartEventTap()
                    }
                    .controlSize(.small)
                }

                Text("Note: After rebuilding locally without a persistent signing certificate, macOS 27 requires removing (−) and re-adding MT760 Companion in Privacy & Security → Accessibility.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var eventLogCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Live Event Log")
                        .font(.headline)
                    Spacer()
                    Button("Clear") {
                        coordinator.clearEventLog()
                    }
                    .controlSize(.small)
                }

                List(coordinator.eventLog) { entry in
                    HStack(spacing: 8) {
                        Text(entry.timestamp, style: .time)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 68, alignment: .leading)
                        Text(entry.category.rawValue)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                        Text(entry.message)
                            .font(.caption)
                            .lineLimit(1)
                    }
                }
                .frame(minHeight: 140)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospacedDigit().weight(.medium))
        }
    }

    private func statusBadge(title: String, ok: Bool, okLabel: String, badLabel: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(ok ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text("\(title): \(ok ? okLabel : badLabel)")
                .font(.caption)
        }
    }
}
