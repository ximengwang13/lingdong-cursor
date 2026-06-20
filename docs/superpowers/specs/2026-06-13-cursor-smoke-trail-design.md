# Cursor Smoke Trail Design

## Goal

Add a separate cursor smoke effect to the mouse options window. Users can upload a smoke image, click a point on the current cursor preview to choose where smoke emits, and have the effect turn on automatically after selection. A dedicated smoke toggle lets users turn the effect off and on later.

## User Flow

1. The mouse options window shows a new "尾烟" toggle and an "上传尾烟" button in the existing "皮肤和效果" section.
2. Clicking "上传尾烟" opens an image picker that accepts standard image files.
3. After an image is selected, the app opens a placement window showing the current cursor image. If no custom cursor skin is available, it uses the current system cursor preview.
4. The user clicks one point on the cursor preview. That point is saved as normalized coordinates in the cursor image, so it scales with the skin size.
5. The app saves the smoke image and placement, turns smoke on automatically, and starts emitting smoke from that point while the cursor moves.

## Architecture

The feature will be independent from the existing "鼠标残影" effect. It will reuse the transparent overlay pattern already used by `CursorTrailOverlay`, but with a new smoke-specific overlay and view so the current residual cursor trail behavior stays unchanged.

Core pieces:

- `CursorSmokeOverlay`: owns the full-screen transparent window, mouse sampling timer, selected smoke image, normalized emitter point, display size, and enabled state.
- `CursorSmokeView`: renders reusable `CALayer` instances for smoke particles. Each emitted layer uses the uploaded smoke image, fades out, grows slightly, and drifts opposite the recent cursor movement for a smoke-like feel.
- `CursorSmokePlacementController`: modal utility window that displays the current cursor preview and records a clicked normalized emitter point.
- `AppSettingsArchive`: stores `cursorSmokeEnabled`, `cursorSmokeImageData`, and `cursorSmokeEmitterPoint`.

## Data Flow

The app stores the smoke image as PNG data beside the existing cursor skin images. The emitter point is stored as normalized `x` and `y` values from `0...1`. Runtime emission converts that normalized point into a screen-space offset using the current cursor display size, so it remains accurate when skin size changes.

When cursor skin changes, skin size changes, or smoke settings load from disk, `AppDelegate` synchronizes the current cursor preview image and display size into the smoke overlay.

## Error Handling

If the user cancels image selection or placement, the previous smoke settings remain unchanged. If the uploaded image cannot be read, the app shows a detail message and leaves smoke disabled. If saved image data cannot be decoded during restore, the app ignores the smoke image and disables smoke rather than failing the rest of settings restore.

## Testing

Add persistence tests for saving and loading the smoke enabled flag, image data, and normalized emitter point. Build the app with SwiftPM after implementation. The placement window and visual overlay will also be checked by running the app locally if build succeeds.
