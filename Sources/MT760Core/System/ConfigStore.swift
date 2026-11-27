import Foundation

/// Persists `CompanionConfig` as pretty-printed JSON in Application Support.
public final class ConfigStore {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = appSupport
                .appendingPathComponent("MT760Companion", isDirectory: true)
                .appendingPathComponent("config.json")
        }
    }

    public func load() -> CompanionConfig {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return CompanionConfig()
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            var loaded = try decoder.decode(CompanionConfig.self, from: data)
            // Ensure newly added built-in profiles appear if user has an older config.
            let existingIDs = Set(loaded.profiles.map { $0.bundleIdentifier.lowercased() })
            for builtIn in AppProfile.builtInProfiles where !existingIDs.contains(builtIn.bundleIdentifier.lowercased()) {
                loaded.profiles.append(builtIn)
            }
            return loaded
        } catch {
            return CompanionConfig()
        }
    }

    public func save(_ config: CompanionConfig) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}
