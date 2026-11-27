import Foundation
import IOKit
import IOKit.ps

/// Reads Rapoo MT760 connection details and live BLE battery percentage from macOS
/// without requiring CoreBluetooth pairing or exclusive HID grabs.
///
/// Primary battery source on macOS 27.2.1 (verified against live MT760 Mini):
/// - IOKit Power Sources (`IOPSCopyPowerSourcesInfo` -> `Rapoo BT Mouse` -> `Current Capacity`)
/// Fallback battery sources:
/// - IORegistry `AppleDeviceManagementHIDEventService` / `IOHIDDevice` (`BatteryPercent`)
public final class DeviceMonitor {
    public init() {}

    public func readSnapshot() -> DeviceSnapshot {
        var snapshot = readHIDDeviceInfo() ?? DeviceSnapshot()
        if let psBattery = readBatteryFromPowerSources() {
            snapshot.batteryPercent = psBattery.percent
            snapshot.batterySource = "IOKit Power Sources"
            if !snapshot.isConnected {
                snapshot.isConnected = true
                snapshot.productName = psBattery.name
                snapshot.transport = "Bluetooth Low Energy"
            }
        } else if let regBattery = readBatteryFromIORegistry() {
            snapshot.batteryPercent = regBattery
            snapshot.batterySource = "IORegistry BatteryPercent"
        }
        snapshot.lastUpdated = Date()
        return snapshot
    }

    // MARK: - HID Device Detection (IOHIDUserDevice / IOHIDDevice)

    private func readHIDDeviceInfo() -> DeviceSnapshot? {
        for serviceClass in ["IOHIDUserDevice", "IOHIDDevice"] {
            if let found = scanIOServices(matchingClass: serviceClass) {
                return found
            }
        }
        return nil
    }

    private func scanIOServices(matchingClass: String) -> DeviceSnapshot? {
        guard let matching = IOServiceMatching(matchingClass) else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }

            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                continue
            }

            let vendorID = dict["VendorID"] as? Int
            let productID = dict["ProductID"] as? Int
            let product = (dict["Product"] as? String) ?? ""

            let isRapooVendor = (vendorID == RapooHardware.vendorID)
            let isRapooName = RapooHardware.knownProductSubstrings.contains {
                product.localizedCaseInsensitiveContains($0)
            }
            let isKeyboard = product.localizedCaseInsensitiveContains("keyboard")

            if (isRapooVendor || isRapooName) && !isKeyboard {
                let transport = (dict["Transport"] as? String) ?? "Bluetooth Low Energy"
                let address = dict["DeviceAddress"] as? String
                let reportInterval = dict["ReportInterval"] as? Int
                let battery = dict["BatteryPercent"] as? Int

                return DeviceSnapshot(
                    isConnected: true,
                    productName: product.isEmpty ? "Rapoo MT760" : product,
                    transport: transport,
                    vendorID: vendorID,
                    productID: productID,
                    deviceAddress: address,
                    reportIntervalMicroseconds: reportInterval,
                    batteryPercent: battery,
                    batterySource: battery != nil ? "IORegistry" : nil
                )
            }
        }
        return nil
    }

    // MARK: - Primary Battery Path: IOKit Power Sources (IOPSCopyPowerSourcesInfo)

    private func readBatteryFromPowerSources() -> (name: String, percent: Int)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let name = desc[kIOPSNameKey as String] as? String else {
                continue
            }

            let isRapoo = RapooHardware.knownProductSubstrings.contains {
                name.localizedCaseInsensitiveContains($0)
            }
            let isKeyboard = name.localizedCaseInsensitiveContains("keyboard")
            if isRapoo && !isKeyboard {
                if let capacity = desc[kIOPSCurrentCapacityKey as String] as? Int {
                    return (name: name, percent: max(0, min(100, capacity)))
                }
            }
        }
        return nil
    }

    // MARK: - Fallback Battery Path: AppleDeviceManagementHIDEventService

    private func readBatteryFromIORegistry() -> Int? {
        for serviceClass in ["AppleDeviceManagementHIDEventService", "IOHIDDevice"] {
            guard let matching = IOServiceMatching(serviceClass) else { continue }
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
                continue
            }
            defer { IOObjectRelease(iterator) }

            while true {
                let service = IOIteratorNext(iterator)
                guard service != 0 else { break }
                defer { IOObjectRelease(service) }

                var propsRef: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                    continue
                }

                let vendorID = dict["VendorID"] as? Int
                let product = (dict["Product"] as? String) ?? ""
                let isRapoo = (vendorID == RapooHardware.vendorID) || RapooHardware.knownProductSubstrings.contains {
                    product.localizedCaseInsensitiveContains($0)
                }
                if isRapoo && !product.localizedCaseInsensitiveContains("keyboard"),
                   let percent = dict["BatteryPercent"] as? Int {
                    return max(0, min(100, percent))
                }
            }
        }
        return nil
    }
}
