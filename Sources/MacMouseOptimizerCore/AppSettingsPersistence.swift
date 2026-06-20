import Foundation

public struct CursorSmokeEmitterPoint: Codable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct AppSettingsArchive: Codable, Equatable {
    public static let defaultTrailInitialOpacity = 0.44
    public static let defaultTrailFadeRate = 1.00
    public static let defaultSmokeInitialOpacity = 0.56
    public static let defaultSmokeFadeRate = 1.00

    public let schemaVersion: Int
    public var mouseSpeed: Double
    public var scrollSpeed: Double
    public var scrollGain: Double
    public var skinSize: Double
    public var naturalScrollEnabled: Bool
    public var mouseTrailEnabled: Bool
    public var cursorSkinEnabled: Bool
    public var activeBuiltInCursorSkinPresetID: String?
    public var scrollBoostEnabled: Bool
    public var cursorSkinImageDataByRole: [String: Data]
    public var cursorSmokeEnabled: Bool
    public var cursorSmokeImageData: Data?
    public var cursorSmokeEmitterPoint: CursorSmokeEmitterPoint?
    public var cursorSmokeIdleEnabled: Bool
    public var cursorAssistEnabled: Bool
    public var trailInitialOpacity: Double
    public var trailFadeRate: Double
    public var smokeInitialOpacity: Double
    public var smokeFadeRate: Double

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case mouseSpeed
        case scrollSpeed
        case scrollGain
        case skinSize
        case naturalScrollEnabled
        case mouseTrailEnabled
        case cursorSkinEnabled
        case activeBuiltInCursorSkinPresetID
        case scrollBoostEnabled
        case cursorSkinImageDataByRole
        case cursorSmokeEnabled
        case cursorSmokeImageData
        case cursorSmokeEmitterPoint
        case cursorSmokeIdleEnabled
        case cursorAssistEnabled
        case trailInitialOpacity
        case trailFadeRate
        case smokeInitialOpacity
        case smokeFadeRate
    }

    public init(
        schemaVersion: Int = 1,
        mouseSpeed: Double,
        scrollSpeed: Double,
        scrollGain: Double,
        skinSize: Double,
        naturalScrollEnabled: Bool,
        mouseTrailEnabled: Bool,
        cursorSkinEnabled: Bool,
        activeBuiltInCursorSkinPresetID: String? = nil,
        scrollBoostEnabled: Bool,
        cursorSkinImageDataByRole: [String: Data],
        cursorSmokeEnabled: Bool = false,
        cursorSmokeImageData: Data? = nil,
        cursorSmokeEmitterPoint: CursorSmokeEmitterPoint? = nil,
        cursorSmokeIdleEnabled: Bool = false,
        cursorAssistEnabled: Bool = false,
        trailInitialOpacity: Double = AppSettingsArchive.defaultTrailInitialOpacity,
        trailFadeRate: Double = AppSettingsArchive.defaultTrailFadeRate,
        smokeInitialOpacity: Double = AppSettingsArchive.defaultSmokeInitialOpacity,
        smokeFadeRate: Double = AppSettingsArchive.defaultSmokeFadeRate
    ) {
        self.schemaVersion = schemaVersion
        self.mouseSpeed = mouseSpeed
        self.scrollSpeed = scrollSpeed
        self.scrollGain = scrollGain
        self.skinSize = skinSize
        self.naturalScrollEnabled = naturalScrollEnabled
        self.mouseTrailEnabled = mouseTrailEnabled
        self.cursorSkinEnabled = cursorSkinEnabled
        self.activeBuiltInCursorSkinPresetID = activeBuiltInCursorSkinPresetID
        self.scrollBoostEnabled = scrollBoostEnabled
        self.cursorSkinImageDataByRole = cursorSkinImageDataByRole
        self.cursorSmokeEnabled = cursorSmokeEnabled
        self.cursorSmokeImageData = cursorSmokeImageData
        self.cursorSmokeEmitterPoint = cursorSmokeEmitterPoint
        self.cursorSmokeIdleEnabled = cursorSmokeIdleEnabled
        self.cursorAssistEnabled = cursorAssistEnabled
        self.trailInitialOpacity = trailInitialOpacity
        self.trailFadeRate = trailFadeRate
        self.smokeInitialOpacity = smokeInitialOpacity
        self.smokeFadeRate = smokeFadeRate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        mouseSpeed = try container.decode(Double.self, forKey: .mouseSpeed)
        scrollSpeed = try container.decode(Double.self, forKey: .scrollSpeed)
        scrollGain = try container.decode(Double.self, forKey: .scrollGain)
        skinSize = try container.decode(Double.self, forKey: .skinSize)
        naturalScrollEnabled = try container.decode(Bool.self, forKey: .naturalScrollEnabled)
        mouseTrailEnabled = try container.decode(Bool.self, forKey: .mouseTrailEnabled)
        cursorSkinEnabled = try container.decode(Bool.self, forKey: .cursorSkinEnabled)
        activeBuiltInCursorSkinPresetID = try container.decodeIfPresent(
            String.self,
            forKey: .activeBuiltInCursorSkinPresetID
        )
        scrollBoostEnabled = try container.decode(Bool.self, forKey: .scrollBoostEnabled)
        cursorSkinImageDataByRole = try container.decode([String: Data].self, forKey: .cursorSkinImageDataByRole)
        cursorSmokeEnabled = try container.decodeIfPresent(Bool.self, forKey: .cursorSmokeEnabled) ?? false
        cursorSmokeImageData = try container.decodeIfPresent(Data.self, forKey: .cursorSmokeImageData)
        cursorSmokeEmitterPoint = try container.decodeIfPresent(
            CursorSmokeEmitterPoint.self,
            forKey: .cursorSmokeEmitterPoint
        )
        cursorSmokeIdleEnabled = try container.decodeIfPresent(Bool.self, forKey: .cursorSmokeIdleEnabled) ?? false
        cursorAssistEnabled = try container.decodeIfPresent(Bool.self, forKey: .cursorAssistEnabled) ?? false
        trailInitialOpacity = try container.decodeIfPresent(
            Double.self,
            forKey: .trailInitialOpacity
        ) ?? Self.defaultTrailInitialOpacity
        trailFadeRate = try container.decodeIfPresent(Double.self, forKey: .trailFadeRate) ?? Self.defaultTrailFadeRate
        smokeInitialOpacity = try container.decodeIfPresent(
            Double.self,
            forKey: .smokeInitialOpacity
        ) ?? Self.defaultSmokeInitialOpacity
        smokeFadeRate = try container.decodeIfPresent(Double.self, forKey: .smokeFadeRate) ?? Self.defaultSmokeFadeRate
    }
}

public final class AppSettingsFileStore {
    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder = JSONDecoder()
    }

    public static func defaultFileURL(fileManager: FileManager = .default) -> URL {
        let applicationSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")

        return applicationSupportURL
            .appendingPathComponent("MacMouseOptimizer", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    public static func defaultStore(fileManager: FileManager = .default) -> AppSettingsFileStore {
        AppSettingsFileStore(fileURL: defaultFileURL(fileManager: fileManager), fileManager: fileManager)
    }

    public func load() throws -> AppSettingsArchive? {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(AppSettingsArchive.self, from: data)
    }

    public func save(_ archive: AppSettingsArchive) throws {
        let data = try encoder.encode(archive)
        let directoryURL = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }
}
