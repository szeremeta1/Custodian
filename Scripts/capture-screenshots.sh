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
# Usage: Scripts/capture-screenshots.sh [--skip-build]

set -euo pipefail

ROOT="${0:A:h:h}"
BUILD="$ROOT/build"
OUT="$ROOT/Docs/Screenshots"
APP_BUNDLE="$BUILD/dd/Build/Products/Debug/Custodian.app"
WINDOW_ID="$BUILD/window-id"
SIZE="1440x900"

mkdir -p "$BUILD" "$OUT"

if [[ "${1:-}" != "--skip-build" ]]; then
  xcodebuild -project "$ROOT/Custodian.xcodeproj" -scheme Custodian -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath "$BUILD/dd" \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= \
    build -quiet
fi

if [[ ! -x "$WINDOW_ID" || "$ROOT/Scripts/window-id.swift" -nt "$WINDOW_ID" ]]; then
  xcrun swiftc -O -o "$WINDOW_ID" "$ROOT/Scripts/window-id.swift"
fi

# shoot <name> <appearance> <demo arguments…>
shoot() {
  local name="$1" appearance="$2"
  shift 2
  # The app quits itself (-demoQuitAfter), so nothing here stops a process.
  open -n -a "$APP_BUNDLE" --args -demoData -demoAppearance "$appearance" -demoWindowSize "$SIZE" \
    -demoQuitAfter 8 -ApplePersistenceIgnoreState YES "$@"
  sleep 3
  # Started from a script while another app is frontmost, SwiftUI may hold
  # the main window back until a reopen event, which a second open sends.
  open -a "$APP_BUNDLE"
  sleep 6  # navigation, charts and Quick Look thumbnails settle
  local pid id="" captured=""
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
  shoot "register$suffix" "$appearance" -demoScreen "workspace:Harbor Dredging" \
    -demoRequest "permit review file" -demoInspector off
done

# Assistants: the Settings pane and the Activity window (light only),
# captured by window title.
TITLE="Assistants" shoot "assistants-settings" light -demoAssistants read-write \
  -demoWindow settings -demoSettingsTab assistants
TITLE="Assistant Activity" shoot "assistants-activity" light -demoAssistants read-write \
  -demoAssistantActivity -demoWindow assistant-activity

# Optional lossy-but-invisible compression (about 4x smaller).
if command -v pngquant >/dev/null; then
  pngquant --quality=85-98 --speed 1 --skip-if-larger --force --ext .png "$OUT"/*.png || true
fi
