# Common Cursor Skin States Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add common cursor skin roles including link, grab, grabbing, move, and copy drag.

**Architecture:** Extend the shared core role enum/mapping, generate upload controls from role metadata, and update the private CoreGraphics registrar to back up both registered CoreGraphics cursors and numeric core cursors. Existing preview/status flows remain driven by `CursorSkinRole.allCases`.

**Tech Stack:** Swift 5.10, AppKit, CoreGraphics private APIs, XCTest mapping tests.

---

### Task 1: Extend Role Mapping

**Files:**
- Modify: `Sources/MacMouseOptimizerCore/CursorSkinRoleMapping.swift`
- Modify: `Tests/MacMouseOptimizerTests/CursorSkinPrivateCoreGraphicsTests.swift`

- [ ] Add `link`, `grab`, `grabbing`, `move`, and `copyDrag` cases.
- [ ] Add localized titles and upload button titles.
- [ ] Add private cursor registration names.
- [ ] Update mapping and title tests.

### Task 2: Generate Upload Buttons From Roles

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] Replace hand-written upload buttons with a loop over `CursorSkinRole.allCases`.
- [ ] Route each upload button through one selector that reads `representedObject`.
- [ ] Remove per-role selector methods that are no longer needed.

### Task 3: Back Up Core Cursors

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] Resolve `CoreCursorCopyImages`.
- [ ] Use it for cursor names with the `com.apple.cursor.` prefix.
- [ ] Keep `CGSCopyRegisteredCursorImages` for `com.apple.coregraphics.*`.
- [ ] Preserve restore by re-registering backed-up images under the same names.

### Task 4: Verify

**Files:**
- No additional files.

- [ ] Run `swift build`.
- [ ] Run `scripts/build_app.sh`.
- [ ] Report `swift test` status and manual GUI validation steps.
