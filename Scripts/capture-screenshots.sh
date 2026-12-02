#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Regenerates Docs/Screenshots/*.png from the DEBUG demo library.
#
# The app is built unsigned-for-distribution (ad-hoc), launched once per
# shot with `-demoData` (an in-memory library of invented agencies and
# requests — the real library is never opened), and each window is
# captured by window number with `screencapture -l`. No keystrokes or
# clicks are sent; navigation comes from the demo launch arguments
# documented in Custodian/Core/Persistence/DemoLibrary.swift.
#
# Requirements: Xcode 27, a logged-in GUI session, and Screen Recording
# permission for the terminal that runs this script.
#
# Usage: Scripts/capture-screenshots.sh [--skip-build] [name-filter]
#   With a filter, only shots whose name contains it are taken.

set -euo pipefail

ROOT="${0:A:h:h}"
BUILD="$ROOT/build"
OUT="$ROOT/Docs/Screenshots"
APP_BUNDLE="$BUILD/dd/Build/Products/Debug/Custodian.app"
WINDOW_ID="$BUILD/window-id"
SIZE="1440x900"

mkdir -p "$BUILD" "$OUT"

SKIP_BUILD=""
if [[ "${1:-}" == "--skip-build" ]]; then SKIP_BUILD=1; shift; fi
FILTER="${1:-}"

if [[ -z "$SKIP_BUILD" ]]; then
  xcodebuild -project "$ROOT/Custodian.xcodeproj" -scheme Custodian -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath "$BUILD/dd" \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= \
    PRODUCT_BUNDLE_IDENTIFIER=org.example.custodian-screenshots \
    build -quiet
fi

if [[ ! -x "$WINDOW_ID" || "$ROOT/Scripts/window-id.swift" -nt "$WINDOW_ID" ]]; then
  xcrun swiftc -O -o "$WINDOW_ID" "$ROOT/Scripts/window-id.swift"
fi

# shoot <name> <appearance> <demo arguments…>
shoot() {
  local name="$1" appearance="$2"
  shift 2
  [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
  # The app quits itself (-demoQuitAfter), so nothing here stops a process.
  open -g -n -a "$APP_BUNDLE" --args -demoData -demoBackground -demoAppearance "$appearance" -demoWindowSize "$SIZE" \
    -demoQuitAfter 10 -ApplePersistenceIgnoreState YES "$@"
  sleep 3
  # Started from a script while another app is frontmost, SwiftUI may hold
  # the main window back until a reopen event, which a second open sends.
  local pid
  pid="$(pgrep -n -f "Debug/Custodian.app/Contents/MacOS/Custodian -demoData" || true)"
  # Only ever to the demo copy: with none running, `open` would start a
  # plain one.
  [[ -n "$pid" ]] && open -g -a "$APP_BUNDLE"
  sleep 6  # navigation, charts and Quick Look thumbnails settle
  local id="" captured=""
  pid="$(pgrep -n -f "Debug/Custodian.app/Contents/MacOS/Custodian -demoData" || true)"
  # The window can be replaced while SwiftUI settles; retry with a fresh id.
  for _ in 1 2 3; do
    [[ -n "$pid" ]] && id="$("$WINDOW_ID" "$pid" ${TITLE:+"$TITLE"} 2>/dev/null || true)"
    if [[ -n "$id" ]] && screencapture -o -x -l"$id" "$OUT/$name.png" 2>/dev/null; then
      captured=1
      break
    fi
    sleep 0.5
  done
  if [[ -n "$captured" ]]; then
    echo "captured $name.png"
  else
    echo "no window for $name" >&2
  fi
  # Let it quit before the next launch.
  while [[ -n "$pid" ]] && ps -p "$pid" >/dev/null 2>&1; do sleep 0.5; done
}

for appearance in light dark; do
  suffix=""
  [[ "$appearance" == dark ]] && suffix="-dark"
  shoot "dashboard$suffix" "$appearance" -demoScreen dashboard
  shoot "requests$suffix" "$appearance" -demoScreen all-requests -demoRequest "Overtime payroll" -demoInspector off
  shoot "request-detail$suffix" "$appearance" -demoScreen "workspace:Township Budget Review" \
    -demoRequest "Tax appeal settlement" -demoInspector on
  shoot "documents$suffix" "$appearance" -demoScreen documents
done

# The Setup Assistant and the Import sheet, on the main window, in both
# appearances.
for appearance in light dark; do
  suffix=""
  [[ "$appearance" == dark ]] && suffix="-dark"
  for step in welcome aboutYou storage workspaces bringIn deadlines; do
    shoot "setup-${step:l}$suffix" "$appearance" -demoEmpty -demoSetup "$step"
  done
  shoot "setup-done$suffix" "$appearance" -demoImported -demoSetup done
  for stage in choose columns values review documents filed; do
    shoot "import-$stage$suffix" "$appearance" -demoImport "$stage"
  done
done

# Import History, the review tray and sample data (light only).
TITLE="Import History" shoot "import-history" light -demoImported -demoWindow import-history
shoot "documents-needs-review" light -demoImported -demoScreen documents -demoDocumentsFilter needs-review
shoot "sample-data" light -demoEmpty -demoSample -demoScreen all-requests -demoInspector off

# Assistants: the Settings pane and the Activity window (light only),
# captured by window title.
TITLE="Assistants" shoot "assistants-settings" light -demoAssistants read-write \
  -demoWindow settings -demoSettingsTab assistants
TITLE="Assistant Activity" shoot "assistants-activity" light -demoAssistants read-write \
  -demoAssistantActivity -demoWindow assistant-activity

# The lock screen, over the main window, in both appearances.
shoot "lock" light -demoScreen dashboard -demoLocked
shoot "lock-dark" dark -demoScreen dashboard -demoLocked

# Optional lossy-but-invisible compression (about 4x smaller).
if command -v pngquant >/dev/null; then
  pngquant --quality=85-98 --speed 1 --skip-if-larger --force --ext .png "$OUT"/*.png || true
fi
