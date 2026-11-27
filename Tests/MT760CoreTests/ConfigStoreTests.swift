import XCTest
@testable import MT760Core

final class ConfigStoreTests: XCTestCase {
    func testSaveAndLoadRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MT760Tests-\(UUID().uuidString)", isDirectory: true)
        let url = tempDir.appendingPathComponent("config.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ConfigStore(fileURL: url)
        var config = CompanionConfig()
        config.smoothScrollPreset = .fluid
        config.thumbWheelMode = .systemVolume
        config.linearPointerCurveEnabled = true
        config.lowBatteryThresholdPercent = 20

        try store.save(config)
        let loaded = store.load()

        XCTAssertEqual(loaded.smoothScrollPreset, .fluid)
        XCTAssertEqual(loaded.thumbWheelMode, .systemVolume)
        XCTAssertTrue(loaded.linearPointerCurveEnabled)
        XCTAssertEqual(loaded.lowBatteryThresholdPercent, 20)
        XCTAssertGreaterThanOrEqual(loaded.profiles.count, AppProfile.builtInProfiles.count)
    }
}
