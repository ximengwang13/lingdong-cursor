# Private CoreGraphics Cursor Skin Design

## Goal

Replace the cursor skin implementation so it changes the system-registered cursor images through private CoreGraphics APIs instead of drawing a tracking overlay window.

## User Choice

The app should use strict private API mode. If the private CoreGraphics cursor registration APIs are unavailable or fail, the app must show an unsupported-system error and leave cursor skin disabled. It must not fall back to the overlay/timer/global-mouse-monitor implementation.

## Architecture

Add a small CoreGraphics private API wrapper inside `Sources/MacMouseOptimizer/main.swift`. The wrapper dynamically resolves the private symbols at runtime with `dlopen`/`dlsym`, backs up the current registered system cursor images with `CGSCopyRegisteredCursorImages`, then registers generated cursor images under the same system cursor names with `CGSRegisterCursorWithImages`.

`CursorSkinOverlay` will be refactored into a cursor-skin controller. It will keep the existing public surface used by `AppDelegate` (`setImage`, `start`, `stop`, `pauseForModal`, `resumeAfterModal`, `displaySize`, preview helpers), but it will no longer create `NSPanel`, `CursorSkinView`, event taps, mouse monitors, or cursor suppression stacks for skin rendering.

## Cursor Roles

The existing UI roles map to these system cursor registration names:

- normal -> `com.apple.coregraphics.Arrow`
- loading -> `com.apple.coregraphics.Wait`
- busy -> `com.apple.cursor.3` (`Forbidden`, matching the previous operation-not-allowed state)

The first implementation will register the normal cursor and any provided loading/busy images. Missing optional roles keep the system cursor unchanged.

## Error Handling

Startup fails if required symbols are missing:

- `CGSMainConnectionID`
- `CGSRegisterCursorWithImages`
- `CGSCopyRegisteredCursorImages`

Startup also fails if cursor registration returns a non-success `CGError`. The UI message should say that the current macOS version does not support private cursor replacement.

## Restore Behavior

Stopping cursor skin re-registers the backed-up images under the affected system cursor names. App termination also calls `stop()`, so the app should try to restore before exit.

## Verification

Automated verification:

- Add pure Swift tests for role-to-system-cursor mapping and cursor registration request construction.
- Run `swift test`.
- Run `swift build`.

Manual verification:

- Build the app with `scripts/build_app.sh`.
- Open `.build/灵动光标.app`.
- Upload a normal cursor skin and enable “鼠标皮肤”.
- Confirm the cursor changes without overlay tracking artifacts.
- Quit or disable skin and confirm the default cursor returns.
