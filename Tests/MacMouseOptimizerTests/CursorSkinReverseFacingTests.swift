import XCTest
@testable import MacMouseOptimizerCore

final class CursorSkinReverseFacingTests: XCTestCase {
    func testRightwardMovementPointsSkinLeft() throws {
        let angle = try XCTUnwrap(CursorSkinReverseFacing.rotationRadians(dx: 10, dy: 0))

        XCTAssertEqual(angle, Double.pi / 2, accuracy: 0.001)
    }

    func testUpwardMovementPointsSkinDown() throws {
        let angle = try XCTUnwrap(CursorSkinReverseFacing.rotationRadians(dx: 0, dy: 10))

        XCTAssertEqual(angle, Double.pi, accuracy: 0.001)
    }

    func testDownwardMovementLeavesSkinPointingUp() throws {
        let angle = try XCTUnwrap(CursorSkinReverseFacing.rotationRadians(dx: 0, dy: -10))

        XCTAssertEqual(angle, 0, accuracy: 0.001)
    }

    func testTinyMovementDoesNotUpdateAngle() {
        XCTAssertNil(CursorSkinReverseFacing.rotationRadians(dx: 0.2, dy: 0.2, minimumDistance: 1.0))
    }

    func testVisibleReverseFacingSkinUsesTransparentCursorFallback() {
        let actions = CursorNativeSuppressionPolicy.actions(
            hasActiveSkin: true,
            hasOverlayWindow: true,
            isPausedForModal: false,
            usesNativeCursorRegistration: false,
            isSystemCursorVisible: true
        )

        XCTAssertTrue(actions.showsSkinOverlay)
        XCTAssertFalse(actions.suppressesSystemCursorWithAPI)
        XCTAssertTrue(actions.appliesTransparentCursor)
        XCTAssertFalse(actions.appliesReplacementCursor)
    }

    func testReverseFacingSkinHidesWithSystemCursor() {
        let actions = CursorNativeSuppressionPolicy.actions(
            hasActiveSkin: true,
            hasOverlayWindow: true,
            isPausedForModal: false,
            usesNativeCursorRegistration: false,
            isSystemCursorVisible: false
        )

        XCTAssertFalse(actions.showsSkinOverlay)
        XCTAssertTrue(actions.appliesTransparentCursor)
    }

    func testNativeRegisteredSkinUsesSystemVisibilityBehavior() {
        let actions = CursorNativeSuppressionPolicy.actions(
            hasActiveSkin: true,
            hasOverlayWindow: true,
            isPausedForModal: false,
            usesNativeCursorRegistration: true,
            isSystemCursorVisible: true
        )

        XCTAssertFalse(actions.showsSkinOverlay)
        XCTAssertFalse(actions.suppressesSystemCursorWithAPI)
        XCTAssertFalse(actions.appliesTransparentCursor)
        XCTAssertTrue(actions.appliesReplacementCursor)
    }

    func testPausedSkinOverlayDoesNotApplyNativeCursorActions() {
        let actions = CursorNativeSuppressionPolicy.actions(
            hasActiveSkin: true,
            hasOverlayWindow: true,
            isPausedForModal: true
        )

        XCTAssertFalse(actions.showsSkinOverlay)
        XCTAssertFalse(actions.suppressesSystemCursorWithAPI)
        XCTAssertFalse(actions.appliesTransparentCursor)
        XCTAssertFalse(actions.appliesReplacementCursor)
    }

    func testCursorSkinRolesUseSystemRegistrationNames() {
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
    }
}
