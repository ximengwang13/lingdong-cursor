import Foundation

public enum CursorSkinRole: String, CaseIterable {
    case normal
    case loading
    case busy
    case link
    case grab
    case grabbing
    case move
    case copyDrag

    public var title: String {
        switch self {
        case .normal:
            return "正常"
        case .loading:
            return "加载"
        case .busy:
            return "忙碌"
        case .link:
            return "链接"
        case .grab:
            return "抓取"
        case .grabbing:
            return "抓取中"
        case .move:
            return "移动"
        case .copyDrag:
            return "复制拖拽"
        }
    }

    public var uploadTitle: String {
        "上传\(title)"
    }

    public var symbolName: String {
        switch self {
        case .normal:
            return "cursorarrow"
        case .loading:
            return "hourglass"
        case .busy:
            return "timer"
        case .link:
            return "hand.point.up.left"
        case .grab:
            return "hand.raised"
        case .grabbing:
            return "hand.raised.fill"
        case .move:
            return "arrow.up.and.down.and.arrow.left.and.right"
        case .copyDrag:
            return "plus.square.on.square"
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
        case .link:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.2")
        case .grab:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.12")
        case .grabbing:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.11")
        case .move:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Move")
        case .copyDrag:
            return PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.5")
        }
    }
}
