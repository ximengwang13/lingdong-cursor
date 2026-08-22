# Cursor Skin Reverse Facing Design

## Goal

Add an optional cursor skin mode that makes the visible skin face opposite the current mouse movement direction. The option is off by default so existing cursor skin behavior remains unchanged.

## User Experience

The mouse options window gains a "反向朝向" toggle in the skin/effects section. When "鼠标皮肤" is enabled and "反向朝向" is off, the app continues to replace registered system cursor images through the current private CoreGraphics path. When "反向朝向" is on, the app draws the active cursor skin in a transparent always-on-top overlay, hides the system cursor with the existing transparent/suppression helpers, and rotates the skin from the most recent movement vector so the skin's visual head points opposite the movement direction. If the pointer is idle, the skin keeps the last resolved angle.

## Architecture

`AppSettingsArchive` stores a new `cursorSkinReverseFacingEnabled` boolean. Decoding older settings defaults this value to `false`.

`AppDelegate` owns a new `NSSwitch`, restores the saved value, includes it in `currentSettingsArchive()`, and synchronizes it whenever the user toggles the option or applies a built-in/custom skin.

`CursorSkinOverlay` keeps its current public surface, but adds a mode flag. In normal mode it keeps using `PrivateCoreGraphicsCursorRegistrar`. In reverse-facing mode it uses the existing overlay-style cursor view path: build a transparent window above normal content, sample `NSEvent.mouseLocation` on a timer, detect the current cursor role with `SystemCursorRoleDetector`, choose the matching skin image with normal-skin fallback, and update a `CALayer` position and rotation.

## Rendering Rules

The uploaded or preset image is treated as having its "head" at the top of the square image. For a movement vector `(dx, dy)`, reverse-facing mode rotates the image so the top points toward `(-dx, -dy)`. Very small movements do not update the angle, preventing jitter while idle or during tiny pointer noise.

Role-specific images continue to work. If the detected system role has no uploaded image, the normal image is used. If detection sees the app's own transparent cursor mask, the previous active role is kept instead of flashing back to normal.

## Error Handling

If reverse-facing overlay startup cannot create a screen window, the feature fails the same way cursor skin startup fails today: disable the skin, show the existing failure message path, and save the disabled state. If system cursor hiding is unavailable, fall back to setting the transparent cursor repeatedly so users still get a useful result.

Pausing for crop/placement modals restores the system cursor and stops the overlay timer. Resuming re-applies the selected rendering mode.

## Testing

Add persistence tests proving the new boolean round-trips and older settings load it as `false`.

Add unit tests for the movement-to-angle helper in `MacMouseOptimizerCore`: movement to the right points the image left, movement upward points the image downward, diagonal movement resolves consistently, and near-zero movement returns `nil`.

Manual verification:

1. Upload or choose a skin, enable "鼠标皮肤", leave "反向朝向" off, and confirm existing registered-cursor behavior still works.
2. Turn on "反向朝向", move the mouse horizontally, vertically, and diagonally, and confirm the visible skin points opposite movement.
3. Stop moving and confirm the last angle is held without jitter.
4. Disable the option and confirm the app returns to normal registered-cursor behavior.
