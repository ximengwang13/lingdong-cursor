import XCTest
@testable import MacMouseOptimizerCore

final class AppTerminationPolicyTests: XCTestCase {
    func testEnabledCursorSkinIsRestoredWhenApplicationTerminates() {
        let actions = AppTerminationPolicy.actions(cursorSkinEnabled: true)

        XCTAssertTrue(actions.shouldRestoreRegisteredCursorSkin)
        XCTAssertFalse(actions.shouldWriteSystemMouseSettings)
        XCTAssertTrue(actions.shouldStopRuntimeOnlyEffects)
    }

    func testDisabledCursorSkinRestoresAnyStrayRegisteredSystemCursors() {
        let actions = AppTerminationPolicy.actions(cursorSkinEnabled: false)

        XCTAssertTrue(actions.shouldRestoreRegisteredCursorSkin)
        XCTAssertFalse(actions.shouldWriteSystemMouseSettings)
        XCTAssertTrue(actions.shouldStopRuntimeOnlyEffects)
    }
}
