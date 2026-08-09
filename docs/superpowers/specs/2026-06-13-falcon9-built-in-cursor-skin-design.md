# Falcon 9 Built-In Cursor Skin Design

## Goal

Add an app-bundled "Falcon 9" cursor skin that users can choose from the mouse skin area without importing files. The preset includes a rocket cursor image and a matching exhaust/smoke image so selecting it produces a complete rocket-with-tail effect.

## User Experience

In the mouse options window, the existing "皮肤和效果" section gains a horizontal "鼠标皮肤" library strip above the per-state upload cards. The first built-in card is "猎鹰九号" and shows a small rocket preview plus a "含尾焰" hint. The existing upload cards remain below it for custom normal/loading/busy/link/grab/grabbing/move/copy-drag images.

Clicking the "猎鹰九号" card immediately applies the preset:

1. Load the bundled Falcon 9 cursor image as the normal cursor skin.
2. Load the bundled exhaust image as the cursor smoke image.
3. Set the smoke emitter point to the rocket tail.
4. Turn on "鼠标皮肤" and "尾焰".
5. Save the settings through the existing settings archive.

This one-click behavior is the default because it matches the user's expectation for choosing a built-in skin. Users can still turn either checkbox off afterward.

## Assets

Generate two project-bound PNG assets with the `imagegen` skill:

- `Resources/BuiltInCursorSkins/Falcon9/falcon9-cursor.png`: transparent, square canvas, vertical Falcon 9-inspired rocket, nose near the top, tail near the bottom, crisp enough to read at 42 px.
- `Resources/BuiltInCursorSkins/Falcon9/falcon9-exhaust.png`: transparent exhaust/smoke sprite, warm flame core with soft gray-white smoke, sized for the existing `CursorSmokeOverlay` particle renderer.

The cursor image should avoid using official SpaceX logos or text. It should be recognizably Falcon 9-inspired through the white body, black interstage/nose details, landing-leg hints, and slender two-stage silhouette.

The built-in image generation path should use the default built-in `image_gen` tool. If transparency is not produced directly, generate on a removable flat chroma-key background, remove the key locally, and validate that the final PNGs have alpha.

## App Architecture

Add a small built-in preset model near the AppKit UI layer:

- `BuiltInCursorSkinPreset`: id, title, subtitle, preview image, cursor image name, smoke image name, emitter point.
- `BuiltInCursorSkinLibrary`: static list of bundled presets and loading helpers.

The first implementation has one preset. The shape should still support adding more presets later without reworking the mouse options layout.

The preset should populate `CursorSkinOverlay` and `CursorSmokeOverlay` through existing methods instead of creating a separate persistence path. Once applied, settings continue to save as image data in `AppSettingsArchive`, so launch restore works the same as uploaded skins.

## UI Details

Place the library strip between the "尾焰" controls and the role upload grid. The strip should be compact, scan-friendly, and not look like a marketing panel. It should use the current AppKit card/button styling, SF Symbol icons where helpful, and a selected/accent border when the applied preset is active.

The existing section copy can mention built-in skins and custom uploads. The role upload grid should be labeled or visually grouped as custom state images so users understand that it remains optional after choosing a preset.

## Error Handling

If a bundled image cannot be loaded, keep the existing settings unchanged, turn off any checkbox that failed to start, and show an options detail message explaining that the built-in skin could not be loaded.

If private cursor registration fails while applying the preset, reuse the current cursor-skin failure behavior and keep the smoke state consistent with the failed apply attempt.

## Testing

Add focused tests for pure logic where possible:

- Built-in preset metadata includes the Falcon 9 preset.
- The Falcon 9 preset has stable asset names and an emitter point inside `0...1`.
- Loading helpers fail gracefully when an asset is missing.

Run `swift test` after implementation. Also build the app and manually verify the mouse options window because the preset UI and real cursor replacement are AppKit/runtime behavior.

## Non-Goals

This design does not add a full marketplace, remote downloads, or multiple themed presets. It also does not generate unique images for every cursor role; the preset starts with the normal cursor plus exhaust, and users can still customize the other roles manually.
