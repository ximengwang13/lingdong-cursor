# Private CoreGraphics Cursor Skin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace overlay-based cursor skin rendering with strict private CoreGraphics system cursor registration.

**Architecture:** Keep the existing AppKit UI and `CursorSkinOverlay` call sites, but replace its internals with a private CoreGraphics registrar. The registrar dynamically resolves private symbols, backs up registered cursor images, registers generated images under system cursor names, and restores affected cursors on stop.

**Tech Stack:** Swift 5.10, AppKit, CoreGraphics, dynamic symbol loading through Darwin `dlopen`/`dlsym`, XCTest for pure mapping tests.

---

### Task 1: Add Test Target And Mapping Tests

**Files:**
- Modify: `Package.swift`
- Create: `Tests/MacMouseOptimizerTests/CursorSkinPrivateCoreGraphicsTests.swift`
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] Add a test target depending on `MacMouseOptimizer`.
- [ ] Expose small internal pure helpers for role-to-CGS mapping and cursor request construction.
- [ ] Write tests that assert normal/loading/busy roles map to deterministic private registration names.
- [ ] Run `swift test` and confirm the new tests fail before implementation if the helpers are missing.

### Task 2: Implement Private Cursor Registrar

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] Add `PrivateCoreGraphicsCursorRegistrar`.
- [ ] Resolve required symbols with `dlopen`/`dlsym`.
- [ ] Convert `NSImage` to single-frame `CGImage` arrays.
- [ ] Register each provided role image with `CGSRegisterCursorWithImages`.
- [ ] Back up affected cursor names with `CGSCopyRegisteredCursorImages`.
- [ ] Restore affected system cursors by re-registering backed-up images.

### Task 3: Refactor CursorSkinOverlay Internals

**Files:**
- Modify: `Sources/MacMouseOptimizer/main.swift`

- [ ] Remove skin overlay window/timer/event-monitor startup from `CursorSkinOverlay`.
- [ ] Keep preview/current-image APIs used by `AppDelegate`.
- [ ] Make `start()` apply private cursor replacements or throw `RuntimeError`.
- [ ] Make `stop()`, `pauseForModal()`, and `resumeAfterModal()` restore/reapply through the registrar.
- [ ] Ensure `displaySize` changes re-register active skin images when enabled.

### Task 4: Verify

**Files:**
- No source file ownership.

- [ ] Run `swift test`.
- [ ] Run `swift build`.
- [ ] Run `scripts/build_app.sh`.
- [ ] Report that real cursor behavior still needs local GUI validation by opening `.build/灵动光标.app`.
