import Foundation

enum CursorSmokeRenderingStyle {
    case standard
    case rocketExhaust
}

struct BuiltInCursorSkinPreset: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let cursorImageResourcePath: String
    let smokeImageResourcePath: String
    let smokeEmitterPoint: CursorSmokeEmitterPoint
    let smokeRenderingStyle: CursorSmokeRenderingStyle
}

enum BuiltInCursorSkinLibrary {
    static let falcon9 = BuiltInCursorSkinPreset(
        id: "falcon9",
        title: "猎鹰九号",
        subtitle: "火箭光标 + 尾焰",
        cursorImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-cursor.png",
        smokeImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-exhaust.png",
        smokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.501, y: 0.839),
        smokeRenderingStyle: .rocketExhaust
    )

    static let presets: [BuiltInCursorSkinPreset] = [
        falcon9
    ]
}
