import XCTest
@testable import MacMouseOptimizerCore

final class CursorSkinPrivateCoreGraphicsTests: XCTestCase {
    func testCursorSkinRolesHaveStableRegistrationNames() {
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .normal),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Arrow")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .loading),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Wait")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .busy),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.3")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .link),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.2")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .grab),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.12")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .grabbing),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.11")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .move),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.coregraphics.Move")
        )
        XCTAssertEqual(
            PrivateCursorRoleMapping.registrationDefinition(for: .copyDrag),
            PrivateCursorRegistrationDefinition(cursorName: "com.apple.cursor.5")
        )
    }

    func testCursorSkinRoleTitlesStayLocalizedForExistingUI() {
        XCTAssertEqual(CursorSkinRole.normal.title, "正常")
        XCTAssertEqual(CursorSkinRole.loading.title, "加载")
        XCTAssertEqual(CursorSkinRole.busy.title, "忙碌")
        XCTAssertEqual(CursorSkinRole.link.title, "链接")
        XCTAssertEqual(CursorSkinRole.grab.title, "抓取")
        XCTAssertEqual(CursorSkinRole.grabbing.title, "抓取中")
        XCTAssertEqual(CursorSkinRole.move.title, "移动")
        XCTAssertEqual(CursorSkinRole.copyDrag.title, "复制拖拽")
    }

    func testBuiltInCursorSkinLibraryContainsFalcon9Preset() {
        XCTAssertEqual(BuiltInCursorSkinLibrary.presets.map(\.id), ["falcon9"])

        let preset = BuiltInCursorSkinLibrary.falcon9
        XCTAssertEqual(preset.title, "猎鹰九号")
        XCTAssertEqual(preset.subtitle, "火箭光标 + 尾焰")
        XCTAssertEqual(preset.cursorImageResourcePath, "BuiltInCursorSkins/Falcon9/falcon9-cursor.png")
        XCTAssertEqual(preset.smokeImageResourcePath, "BuiltInCursorSkins/Falcon9/falcon9-exhaust.png")
    }

    func testFalcon9EmitterPointIsInsideCursorImage() {
        let point = BuiltInCursorSkinLibrary.falcon9.smokeEmitterPoint

        XCTAssertGreaterThanOrEqual(point.x, 0)
        XCTAssertLessThanOrEqual(point.x, 1)
        XCTAssertGreaterThanOrEqual(point.y, 0)
        XCTAssertLessThanOrEqual(point.y, 1)
        XCTAssertEqual(point.x, 0.50, accuracy: 0.001)
        XCTAssertEqual(point.y, 0.894, accuracy: 0.001)
    }
}
