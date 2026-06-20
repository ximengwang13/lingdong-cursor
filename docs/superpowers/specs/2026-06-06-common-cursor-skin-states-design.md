# Common Cursor Skin States Design

## Goal

Expand cursor skins from normal/loading/busy to the common pointer states users expect during daily macOS use.

## State Set

The app supports these roles:

- normal -> `com.apple.coregraphics.Arrow`
- loading -> `com.apple.coregraphics.Wait`
- busy -> `com.apple.cursor.3`
- link -> `com.apple.cursor.2`
- grab -> `com.apple.cursor.12`
- grabbing -> `com.apple.cursor.11`
- move -> `com.apple.coregraphics.Move`
- copyDrag -> `com.apple.cursor.5`

Normal remains required. All other roles are optional; if a role image is not uploaded, that system cursor is not replaced.

## UI

The upload button row should be generated from `CursorSkinRole.allCases`. Adding another role later should require updating the role enum/mapping only, not adding new selectors and button methods.

## Private API Backup

`com.apple.coregraphics.*` cursor names continue using `CGSCopyRegisteredCursorImages`.

`com.apple.cursor.*` names use `CoreCursorCopyImages` with the numeric suffix as the cursor ID. This keeps backup/restore working for grab, grabbing, link, copy drag, and busy/forbidden states.

## Verification

- Update mapping tests for all eight roles.
- Run `swift build`.
- Run `scripts/build_app.sh`.
- `swift test` remains blocked locally if XCTest is unavailable, but tests should run in a full Xcode/CI environment.
