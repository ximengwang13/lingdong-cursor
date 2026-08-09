import Foundation

public enum CursorSkinRole: String, CaseIterable {
    case normal
    case loading
    case busy

    public var title: String {
        switch self {
        case .normal:
            return "正常"
        case .loading:
            return "加载"
        case .busy:
            return "忙碌"
        }
    }
}

public struct PrivateCursorRegistrationDefinition: Equatable {
    public let cursorName: String
    public let frameDuration: Double

    public init(cursorName: String, frameDuration: Double = 0) {
        self.cursorName = cursorName
        self.frameDuration = frameDuration
    }
}

public enum PrivateCursorRoleMapping {
    public static func registrationDefinition(for role: CursorSkinRole) -> PrivateCursorRegistrationDefinition {
        switch role {
        case .normal:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Arrow")
        case .loading:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Wait")
        case .busy:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.3")
        }
    }
}
