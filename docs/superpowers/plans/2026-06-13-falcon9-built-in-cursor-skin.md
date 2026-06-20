# Falcon 9 Built-In Cursor Skin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a built-in "猎鹰九号" cursor skin card that applies a bundled rocket cursor plus exhaust tail smoke in one click.

**Architecture:** Store preset metadata in `MacMouseOptimizerCore` so it can be tested without AppKit. Keep image loading and UI in `Sources/MacMouseOptimizer/main.swift`, using bundled PNG resources copied into the app by `scripts/build_app.sh` and a repo-resource fallback for `swift run`. Apply the preset through existing `CursorSkinOverlay` and `CursorSmokeOverlay` methods so persistence remains unchanged.

**Tech Stack:** Swift 5.10, AppKit, SwiftPM tests, bundled PNG resources, existing cursor/smoke overlay classes.

---

### Task 1: Add Preset Metadata

**Files:**
- Create: `Sources/MacMouseOptimizerCore/BuiltInCursorSkinLibrary.swift`
- Modify: `Tests/MacMouseOptimizerTests/CursorSkinPrivateCoreGraphicsTests.swift`

- [ ] **Step 1: Write failing metadata tests**

Add tests:

```swift
func testBuiltInCursorSkinLibraryContainsFalcon9Preset() {
    XCTAssertEqual(BuiltInCursorSkinLibrary.presets.map(\.id), ["falcon9"])

    let preset = BuiltInCursorSkinLibrary.falcon9
    XCTAssertEqual(preset.title, "猎鹰九号")
    XCTAssertEqual(preset.subtitle, "火箭光标 + 尾焰")
    XCTAssertEqual(preset.cursorImageResourcePath, "BuiltInCursorSkins/Falcon9/falcon9-cursor.png")
    XCTAssertEqual(preset.smokeImageResourcePath, "BuiltInCursorSkins/Falcon9/falcon9-exhaust.png")
}

func testFalcon9EmitterPointIsInsideCursorImage() {
    let point = BuiltInCursorSkinLibrary.falcon9.smokeEmitterPoint

    XCTAssertGreaterThanOrEqual(point.x, 0)
    XCTAssertLessThanOrEqual(point.x, 1)
    XCTAssertGreaterThanOrEqual(point.y, 0)
    XCTAssertLessThanOrEqual(point.y, 1)
    XCTAssertEqual(point.x, 0.50, accuracy: 0.001)
    XCTAssertEqual(point.y, 0.88, accuracy: 0.001)
}
```

- [ ] **Step 2: Verify the tests fail**

Run: `swift test --filter CursorSkinPrivateCoreGraphicsTests/testBuiltInCursorSkinLibraryContainsFalcon9Preset`

Expected: fail because `BuiltInCursorSkinLibrary` does not exist.

- [ ] **Step 3: Implement the metadata**

Create:

```swift
import Foundation

public struct BuiltInCursorSkinPreset: Equatable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let cursorImageResourcePath: String
    public let smokeImageResourcePath: String
    public let smokeEmitterPoint: CursorSmokeEmitterPoint

    public init(
        id: String,
        title: String,
        subtitle: String,
        cursorImageResourcePath: String,
        smokeImageResourcePath: String,
        smokeEmitterPoint: CursorSmokeEmitterPoint
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.cursorImageResourcePath = cursorImageResourcePath
        self.smokeImageResourcePath = smokeImageResourcePath
        self.smokeEmitterPoint = smokeEmitterPoint
    }
}

public enum BuiltInCursorSkinLibrary {
    public static let falcon9 = BuiltInCursorSkinPreset(
        id: "falcon9",
        title: "猎鹰九号",
        subtitle: "火箭光标 + 尾焰",
        cursorImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-cursor.png",
        smokeImageResourcePath: "BuiltInCursorSkins/Falcon9/falcon9-exhaust.png",
        smokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.50, y: 0.88)
    )

    public static let presets: [BuiltInCursorSkinPreset] = [
        falcon9
    ]
}
```

- [ ] **Step 4: Verify green**

Run: `swift test --filter CursorSkinPrivateCoreGraphicsTests`

Expected: pass.

### Task 2: Generate and Bundle Assets

**Files:**
- Create: `Resources/BuiltInCursorSkins/Falcon9/falcon9-cursor.png`
- Create: `Resources/BuiltInCursorSkins/Falcon9/falcon9-exhaust.png`
- Modify: `scripts/build_app.sh`

- [ ] **Step 1: Generate the two images**

Use the `imagegen` skill with project-bound outputs. The rocket prompt should create a logo-free Falcon 9-inspired vertical rocket on a flat chroma-key background; the exhaust prompt should create a separate flame/smoke sprite on the same kind of background. Remove the chroma key locally and validate alpha.

- [ ] **Step 2: Copy resources into packaged apps**

In `scripts/build_app.sh`, add:

```bash
BUILT_IN_SKINS_DIR="$ROOT_DIR/Resources/BuiltInCursorSkins"
```

After the icon copy block, add:

```bash
if [[ -d "$BUILT_IN_SKINS_DIR" ]]; then
  mkdir -p "$STAGED_APP/Contents/Resources"
  ditto --noextattr --noqtn "$BUILT_IN_SKINS_DIR" "$STAGED_APP/Contents/Resources/BuiltInCursorSkins"
fi
```

- [ ] **Step 3: Verify assets and package copy**

Run: `file Resources/BuiltInCursorSkins/Falcon9/falcon9-cursor.png Resources/BuiltInCursorSkins/Falcon9/falcon9-exhaust.png`

Expected: both are PNG images.

Run: `scripts/build_app.sh`

Expected: app builds and contains `Contents/Resources/BuiltInCursorSkins/Falcon9/`.

### Task 3: Add Resource Loading and UI Application

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] **Step 1: Add loading helpers**

Add an AppDelegate helper:

```swift
private func image(for preset: BuiltInCursorSkinPreset, resourcePath: KeyPath<BuiltInCursorSkinPreset, String>) -> NSImage? {
    let relativePath = preset[keyPath: resourcePath]
    for baseURL in builtInResourceBaseURLs() {
        let url = baseURL.appendingPathComponent(relativePath)
        if let image = NSImage(contentsOf: url) {
            return image
        }
    }
    return nil
}

private func builtInResourceBaseURLs() -> [URL] {
    var urls: [URL] = []
    if let resourceURL = Bundle.main.resourceURL {
        urls.append(resourceURL)
    }
    urls.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources"))
    return urls
}
```

- [ ] **Step 2: Add preset card UI**

Create a compact horizontal strip using existing `NSStackView`, `AppTheme.styleCard`, `makeButton`, and preview `NSImageView` patterns. Insert it between the tail-smoke action row and `skinPreviewRow()`.

- [ ] **Step 3: Add apply action**

Add an action method:

```swift
@objc private func applyBuiltInCursorSkin(_ sender: NSButton) {
    let presets = BuiltInCursorSkinLibrary.presets
    guard presets.indices.contains(sender.tag) else {
        return
    }

    applyBuiltInCursorSkin(presets[sender.tag])
}
```

Add an implementation that loads cursor and smoke images, calls `cursorSkinOverlay.replaceImages([.normal: cursorImage])`, calls `cursorSmokeOverlay.replaceConfiguration(image: smokeImage, emitterPoint: preset.smokeEmitterPoint)`, starts both overlays, updates both checkboxes, updates previews/status text, and saves current settings.

- [ ] **Step 4: Verify build**

Run: `swift build`

Expected: build succeeds.

### Task 4: Final Verification

**Files:**
- Verify: full project

- [ ] **Step 1: Run tests**

Run: `swift test`

Expected: pass.

- [ ] **Step 2: Build packaged app**

Run: `scripts/build_app.sh`

Expected: app bundle builds and codesign verification passes.

- [ ] **Step 3: Manual visual check**

Open `.build/灵动光标.app`, open "鼠标选项", confirm the "鼠标皮肤" library strip displays "猎鹰九号", and click it. Expected behavior: the cursor skin checkbox and tail-smoke checkbox turn on, the normal cursor preview shows the rocket, and the smoke status reports a configured emitter point.
