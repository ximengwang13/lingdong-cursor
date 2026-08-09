public struct CursorNativeSuppressionActions {
    public let showsSkinOverlay: Bool
    public let suppressesSystemCursorWithAPI: Bool
    public let appliesTransparentCursor: Bool
    public let appliesReplacementCursor: Bool
}

public enum CursorNativeSuppressionPolicy {
    public static func actions(
        hasActiveSkin: Bool,
        hasOverlayWindow: Bool,
        isPausedForModal: Bool,
        usesNativeCursorRegistration: Bool = false,
        isSystemCursorVisible: Bool = true
    ) -> CursorNativeSuppressionActions {
        let canRenderSkin = hasActiveSkin && hasOverlayWindow && !isPausedForModal
        let usesSkinOverlay = canRenderSkin && !usesNativeCursorRegistration
        return CursorNativeSuppressionActions(
            showsSkinOverlay: usesSkinOverlay && isSystemCursorVisible,
            suppressesSystemCursorWithAPI: false,
            appliesTransparentCursor: usesSkinOverlay,
            appliesReplacementCursor: canRenderSkin && usesNativeCursorRegistration
        )
    }
}
