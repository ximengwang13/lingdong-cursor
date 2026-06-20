import Foundation

public struct BuiltInCursorSkinPreset: Equatable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let cursorImageResourcePath: String
    public let smokeImageResourcePath: String
    public let smokeEmitterPoint: CursorSmokeEmitterPoint

    public init(
        id: String,
        title: String,
        subtitle: String,
        cursorImageResourcePath: String,
        smokeImageResourcePath: String,
        smokeEmitterPoint: CursorSmokeEmitterPoint
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.cursorImageResourcePath = cursorImageResourcePath
        self.smokeImageResourcePath = smokeImageResourcePath
        self.smokeEmitterPoint = smokeEmitterPoint
    }
}

public enum BuiltInCursorSkinLibrary {
    public static let falcon9 = BuiltInCursorSkinPreset(
        id: "falcon9",
        title: "猎鹰九号",
        subtitle: "火箭光标 + 尾焰",
        cursorImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-cursor.png",
        smokeImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-exhaust.png",
        smokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.50, y: 0.894)
    )

    public static let presets: [BuiltInCursorSkinPreset] = [
        falcon9
    ]
}
