# Cursor Smoke Trail Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a separate cursor smoke effect that lets users upload a smoke image, click a cursor-preview point as the emitter, and toggle the effect afterward.

**Architecture:** Extend settings persistence with smoke configuration, then add AppKit UI for upload and placement. Implement smoke rendering as a separate transparent overlay so existing cursor skin and cursor trail behavior remain unchanged.

**Tech Stack:** Swift 5.10, AppKit, Core Animation, SwiftPM, XCTest.

---

## File Structure

- Modify `Sources/MacMouseOptimizerCore/AppSettingsPersistence.swift` to store smoke state, smoke PNG data, and normalized emitter point.
- Modify `Tests/MacMouseOptimizerTests/AppSettingsPersistenceTests.swift` to cover smoke persistence.
- Modify `Sources/MacMouseOptimizer/main.swift` to add the smoke overlay, placement window, mouse options controls, restore/save wiring, and visual synchronization.

## Task 1: Persist Smoke Settings

**Files:**
- Modify: `Sources/MacMouseOptimizerCore/AppSettingsPersistence.swift`
- Test: `Tests/MacMouseOptimizerTests/AppSettingsPersistenceTests.swift`

- [ ] **Step 1: Write the failing persistence test**

Add an archive case that sets:

```swift
cursorSmokeEnabled: true,
cursorSmokeImageData: Data([0x44, 0x55]),
cursorSmokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.25, y: 0.75)
```

Assert the loaded archive equals the saved archive and preserves all three smoke fields.

- [ ] **Step 2: Run the focused test and verify it fails**

Run: `swift test --filter AppSettingsPersistenceTests`

Expected before implementation: compile failure because `CursorSmokeEmitterPoint` and the smoke archive fields do not exist.

- [ ] **Step 3: Add the persistence model**

Add `CursorSmokeEmitterPoint: Codable, Equatable` with public `x` and `y` `Double` values. Add `cursorSmokeEnabled`, `cursorSmokeImageData`, and `cursorSmokeEmitterPoint` to `AppSettingsArchive` and its initializer.

- [ ] **Step 4: Run the focused test and verify it passes**

Run: `swift test --filter AppSettingsPersistenceTests`

Expected after implementation: tests compile and pass when the local XCTest toolchain is available.

## Task 2: Add Smoke Overlay Rendering

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] **Step 1: Add `CursorSmokeView`**

Create a view that owns a pool of reusable `CALayer`s. Each emission sets the smoke image, positions it at the current mouse point plus the normalized cursor offset, fades opacity to zero, scales up slightly, and drifts against recent cursor movement.

- [ ] **Step 2: Add `CursorSmokeOverlay`**

Create an overlay owner mirroring `CursorTrailOverlay`: full-screen transparent window, screen rebuild observer, sampling timer, `start()`, `stop()`, `setSmokeImage`, `setEmitterPoint`, and `setCursorDisplaySize`.

- [ ] **Step 3: Synchronize display state**

Add an AppDelegate helper that sends the current skin size and selected emitter point to the overlay after skin changes, smoke settings changes, and saved settings restore.

## Task 3: Add Upload and Placement UI

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] **Step 1: Add controls**

Add a `尾烟` checkbox and an `上传尾烟` action row to the existing "皮肤和效果" section. The toggle starts or stops `CursorSmokeOverlay`. The upload button opens an image picker.

- [ ] **Step 2: Add `CursorSmokePlacementController`**

Display the current cursor preview image in a small utility window. On click, convert the click location to normalized coordinates, call the apply handler, and close the window. Include cancel behavior that leaves previous settings unchanged.

- [ ] **Step 3: Wire upload flow**

After selecting a valid smoke image, show the placement controller. When the user clicks a point, store the smoke image and point, turn the smoke checkbox on, start the overlay, update status text, and save settings.

## Task 4: Restore, Save, and Verify

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`
- Modify: `Tests/MacMouseOptimizerTests/AppSettingsPersistenceTests.swift`

- [ ] **Step 1: Restore saved smoke settings**

On launch, decode saved smoke data into `NSImage`, restore the normalized emitter point, and start smoke only if `cursorSmokeEnabled` is true and the image is valid.

- [ ] **Step 2: Save current smoke settings**

Include smoke enabled state, PNG image data, and emitter point in `currentSettingsArchive()`.

- [ ] **Step 3: Run verification**

Run:

```bash
swift test
swift build
```

Expected: both pass when XCTest and the macOS SDK are available. If the local toolchain blocks XCTest, report the exact environment error and run all available non-test checks.
