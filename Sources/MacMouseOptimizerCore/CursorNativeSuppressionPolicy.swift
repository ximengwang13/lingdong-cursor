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
        isPausedForModal: Bool
    ) -> CursorNativeSuppressionActions {
        let canRenderSkin = hasActiveSkin && hasOverlayWindow && !isPausedForModal
        return CursorNativeSuppressionActions(
            showsSkinOverlay: canRenderSkin,
            suppressesSystemCursorWithAPI: canRenderSkin,
            appliesTransparentCursor: canRenderSkin,
            appliesReplacementCursor: canRenderSkin
        )
    }
}
