import XCTest
@testable import MacMouseOptimizerCore

final class CursorRestoreSnapshotPlanTests: XCTestCase {
    func testExistingPrimaryBackupPreventsNativeSnapshotRead() {
        let plan = CursorRestoreSnapshotPlan.plan(
            primaryName: "com.apple.coregraphics.Arrow",
            aliases: ["com.apple.cursor.0"],
            existingBackupNames: ["com.apple.coregraphics.Arrow"]
        )

        XCTAssertFalse(plan.needsNativeSnapshot)
        XCTAssertEqual(plan.aliasesToRestoreFromPrimaryBackup, ["com.apple.cursor.0"])
    }

    func testMissingPrimaryBackupRequiresNativeSnapshot() {
        let plan = CursorRestoreSnapshotPlan.plan(
            primaryName: "com.apple.coregraphics.Arrow",
            aliases: ["com.apple.cursor.0"],
            existingBackupNames: []
        )

        XCTAssertTrue(plan.needsNativeSnapshot)
        XCTAssertTrue(plan.aliasesToRestoreFromPrimaryBackup.isEmpty)
    }

    func testExistingPrimaryAndAliasBackupsNeedNoAdditionalRestoreSources() {
        let plan = CursorRestoreSnapshotPlan.plan(
            primaryName: "com.apple.coregraphics.Arrow",
            aliases: ["com.apple.cursor.0"],
            existingBackupNames: ["com.apple.coregraphics.Arrow", "com.apple.cursor.0"]
        )

        XCTAssertFalse(plan.needsNativeSnapshot)
        XCTAssertTrue(plan.aliasesToRestoreFromPrimaryBackup.isEmpty)
    }
}
