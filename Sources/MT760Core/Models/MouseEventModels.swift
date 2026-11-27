import Foundation

/// Known hardware identifiers for the Rapoo MT760 series (verified on macOS 27.2.1).
public enum RapooHardware {
    /// Rapoo USB/BLE Vendor ID (0x24AE / 9390).
    public static let vendorID: Int = 0x24AE

    /// Known MT760 BLE / 2.4GHz Product IDs (0x4500 verified on live MT760 Mini BLE).
    public static let knownProductIDs: Set<Int> = [
        0x4500, // Rapoo MT760 Mini / MT760 BT Mouse (BLE)
        0x4005, // Rapoo MT760 2.4GHz receiver variant
        0x4105, // Rapoo MT760L / Pro variant
        0x2015  // Rapoo multi-mode receiver variant
    ]

    /// Product name substrings that identify a Rapoo MT760 mouse.
    public static let knownProductSubstrings: [String] = [
        "Rapoo BT Mouse",
        "MT760",
        "RAPOO"
    ]

    /// Unique 64-bit tag applied to `.eventSourceUserData` on every synthetic CGEvent
    /// posted by MT760 Companion to prevent event-tap feedback loops.
    public static let syntheticEventTag: Int64 = 0x4D54_3736_3043_4F4D // "MT760COM"
}

/// Live snapshot of the connected Rapoo mouse from IOKit Power Sources & IORegistry.
public struct DeviceSnapshot: Equatable, Sendable {
    public var isConnected: Bool
    public var productName: String
    public var transport: String
    public var vendorID: Int?
    public var productID: Int?
    public var deviceAddress: String?
    public var reportIntervalMicroseconds: Int?
    public var batteryPercent: Int?
    public var batterySource: String?
    public var lastUpdated: Date

    public init(
        isConnected: Bool = false,
        productName: String = "Rapoo MT760",
        transport: String = "Disconnected",
        vendorID: Int? = nil,
        productID: Int? = nil,
        deviceAddress: String? = nil,
        reportIntervalMicroseconds: Int? = nil,
        batteryPercent: Int? = nil,
        batterySource: String? = nil,
        lastUpdated: Date = Date()
    ) {
        self.isConnected = isConnected
        self.productName = productName
        self.transport = transport
        self.vendorID = vendorID
        self.productID = productID
        self.deviceAddress = deviceAddress
        self.reportIntervalMicroseconds = reportIntervalMicroseconds
        self.batteryPercent = batteryPercent
        self.batterySource = batterySource
        self.lastUpdated = lastUpdated
    }

    public var nominalPollingHz: Int? {
        guard let us = reportIntervalMicroseconds, us > 0 else { return nil }
        return Int((1_000_000.0 / Double(us)).rounded())
    }
}

/// Live polling-rate and jitter telemetry.
public struct PollingMetrics: Equatable, Sendable {
    public var currentHz: Double
    public var peakHz: Double
    public var averageIntervalMs: Double
    public var jitterMs: Double
    public var sampleCount: Int

    public init(
        currentHz: Double = 0,
        peakHz: Double = 0,
        averageIntervalMs: Double = 0,
        jitterMs: Double = 0,
        sampleCount: Int = 0
    ) {
        self.currentHz = currentHz
        self.peakHz = peakHz
        self.averageIntervalMs = averageIntervalMs
        self.jitterMs = jitterMs
        self.sampleCount = sampleCount
    }
}

/// Structured live event log entry for Diagnostics.
public struct EventLogEntry: Identifiable, Equatable, Sendable {
    public enum Category: String, Sendable {
        case scroll = "Scroll"
        case thumbWheel = "Thumb"
        case button = "Button"
        case gesture = "Gesture"
        case profile = "Profile"
        case system = "System"
    }

    public let id: UUID
    public let timestamp: Date
    public let category: Category
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), category: Category, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.message = message
    }
}
