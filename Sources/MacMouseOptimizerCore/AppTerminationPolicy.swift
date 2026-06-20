import Foundation

public struct AppTerminationActions: Equatable {
    public let shouldRestoreRegisteredCursorSkin: Bool
    public let shouldWriteSystemMouseSettings: Bool
    public let shouldStopRuntimeOnlyEffects: Bool

    public init(
        shouldRestoreRegisteredCursorSkin: Bool,
        shouldWriteSystemMouseSettings: Bool,
        shouldStopRuntimeOnlyEffects: Bool
    ) {
        self.shouldRestoreRegisteredCursorSkin = shouldRestoreRegisteredCursorSkin
        self.shouldWriteSystemMouseSettings = shouldWriteSystemMouseSettings
        self.shouldStopRuntimeOnlyEffects = shouldStopRuntimeOnlyEffects
    }
}

public enum AppTerminationPolicy {
    public static func actions(cursorSkinEnabled _: Bool) -> AppTerminationActions {
        AppTerminationActions(
            shouldRestoreRegisteredCursorSkin: true,
            shouldWriteSystemMouseSettings: false,
            shouldStopRuntimeOnlyEffects: true
        )
    }
}
