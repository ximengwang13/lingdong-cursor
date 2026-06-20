import Foundation

public struct CursorRestorePlan: Equatable {
    public let needsNativeSnapshot: Bool
    public let aliasesToRestoreFromPrimaryBackup: [String]

    public init(needsNativeSnapshot: Bool, aliasesToRestoreFromPrimaryBackup: [String]) {
        self.needsNativeSnapshot = needsNativeSnapshot
        self.aliasesToRestoreFromPrimaryBackup = aliasesToRestoreFromPrimaryBackup
    }
}

public enum CursorRestoreSnapshotPlan {
    public static func plan(
        primaryName: String,
        aliases: [String],
        existingBackupNames: Set<String>
    ) -> CursorRestorePlan {
        if existingBackupNames.contains(primaryName) {
            return CursorRestorePlan(
                needsNativeSnapshot: false,
                aliasesToRestoreFromPrimaryBackup: aliases.filter { !existingBackupNames.contains($0) }
            )
        }

        return CursorRestorePlan(
            needsNativeSnapshot: true,
            aliasesToRestoreFromPrimaryBackup: []
        )
    }
}
