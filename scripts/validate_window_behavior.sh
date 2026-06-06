#!/bin/sh
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SOURCE_FILE="$ROOT_DIR/Sources/MacMouseOptimizer/main.swift"

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

APP_DELEGATE_SOURCE=$(sed -n '/final class AppDelegate/,$p' "$SOURCE_FILE")

for forbidden in \
  'collapsedWindow' \
  'collapseWindows' \
  'expandWindows' \
  'buildCollapsedWindow' \
  'positionCollapsedWindow' \
  'title: "收起"' \
  'title: "展开"'
do
  if grep -Fq "$forbidden" "$SOURCE_FILE"; then
    fail "Forbidden expand/collapse app behavior remains: $forbidden"
  fi
done

for forbidden in \
  'NSPanel(' \
  '.nonactivatingPanel' \
  'canJoinAllSpaces' \
  'hidesOnDeactivate = false' \
  'isFloatingPanel' \
  'level = .floating'
do
  if printf '%s\n' "$APP_DELEGATE_SOURCE" | grep -Fq "$forbidden"; then
    fail "Forbidden floating app window behavior remains in AppDelegate: $forbidden"
  fi
done

printf '%s\n' "App window behavior validation passed."
