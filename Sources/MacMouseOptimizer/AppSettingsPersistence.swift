import AppKit
import Foundation

struct CursorSmokeEmitterPoint: Codable, Equatable {
    var x: Double
    var y: Double
}

struct AppSettingsArchive: Codable, Equatable {
    static let defaultTrailInitialOpacity = 0.44
    static let defaultTrailFadeRate = 1.00
    static let defaultSmokeInitialOpacity = 0.56
    static let defaultSmokeFadeRate = 1.00

    var mouseSpeed: Double
    var scrollSpeed: Double
    var scrollGain: Double
    var skinSize: Double
    var naturalScrollEnabled: Bool
    var mouseTrailEnabled: Bool
    var cursorSkinEnabled: Bool
    var activeBuiltInCursorSkinPresetID: String? = nil
    var cursorSkinReverseFacingEnabled: Bool? = nil
    var scrollBoostEnabled: Bool
    var cursorSkinImageDataByRole: [String: Data]
    var cursorAssistEnabled: Bool
    var cursorSmokeEnabled: Bool
    var cursorSmokeImageData: Data?
    var cursorSmokeEmitterPoint: CursorSmokeEmitterPoint?
    var cursorSmokeIdleEnabled: Bool
    var trailInitialOpacity: Double
    var trailFadeRate: Double
    var smokeInitialOpacity: Double
    var smokeFadeRate: Double
}

final class AppSettingsFileStore {
    let url: URL

    init(url: URL) {
        self.url = url
    }

    static func defaultStore() -> AppSettingsFileStore {
        let supportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return AppSettingsFileStore(url: supportURL
            .appendingPathComponent("MacMouseOptimizer", isDirectory: true)
            .appendingPathComponent("settings.json"))
    }

    func load() throws -> AppSettingsArchive? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(AppSettingsArchive.self, from: data)
    }

    func save(_ archive: AppSettingsArchive) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(archive)
        try data.write(to: url, options: [.atomic])
    }
}
