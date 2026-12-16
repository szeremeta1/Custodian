#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Custodian: builds a Developer ID signed, notarized and stapled Custodian.app and DMG.
#
#   Scripts/release.sh [--install] [--resume]
#
#   --install  after the DMG is done, quits Custodian and replaces /Applications/Custodian.app with the new build.
#              The library lives in the app's sandbox container, not in the app, so it is untouched.
#   --resume   skips the build and continues a notarization that timed out (uses build/Release/.notary-id).
#
# Output: build/Release/Custodian.app, build/Release/Custodian-<version>.dmg and Custodian-<version>.dmg.built-from
# (the commit and the DMG's SHA-256, which Scripts/publish.sh checks before it tags and uploads anything).
#
# Environment:
#   CUSTODIAN_TEAM_ID         the Developer ID team (default 7WMQ9ZV6V8). It must be the team that signed the copy
#                             already installed, or macOS asks before the new copy may open the library's container.
#   CUSTODIAN_NOTARY_PROFILE  notarytool keychain profile (default custodian-notary-<team>), created once with:
#                             xcrun notarytool store-credentials custodian-notary-<team> --key <AuthKey_….p8> \
#                               --key-id <key id> --issuer <issuer id>
#                             Any profile for the same team works, e.g. vespertine-notary-7WMQ9ZV6V8.
#   CUSTODIAN_SPARKLE_ACCOUNT keychain account of the Sparkle EdDSA key (default custodian)
#   CUSTODIAN_ALLOW_DIRTY=1   allows a test build from a working tree with changes (never for a real release)
#
# Prompt-free path for a headless session (ssh). Opt-in: set CUSTODIAN_SIGN_KEYCHAIN and nothing else changes for
# the default path above. It never touches the login keychain, so it can't raise a SecurityAgent dialog:
#   CUSTODIAN_SIGN_KEYCHAIN   a dedicated keychain file holding the Developer ID Application identity
#   CUSTODIAN_SIGN_IDENTITY   that identity's SHA-1 (required with the keychain)
#   CUSTODIAN_SIGN_KEYCHAIN_PW_FILE  optional: file holding the keychain password; the script unlocks it (never prints it)
#   CUSTODIAN_NOTARY_KEY, CUSTODIAN_NOTARY_KEY_ID, CUSTODIAN_NOTARY_ISSUER
#                             App Store Connect API key (.p8), its key id and issuer id, used instead of a keychain profile
#   CUSTODIAN_SPARKLE_PUBKEY  the SUPublicEDKey the build must carry (default: the key of the installed app, if any).
#                             The Sparkle private key lives in the login keychain, so it isn't read here.
# The archive is signed straight with that identity (manual signing, no provisioning updates, no export step: the app
# needs no provisioning profile). --install refuses to run while Custodian is open instead of quitting it.
set -euo pipefail
cd "$(dirname $0)/.."

team=${CUSTODIAN_TEAM_ID:-7WMQ9ZV6V8}
profile=${CUSTODIAN_NOTARY_PROFILE:-custodian-notary-$team}
account=${CUSTODIAN_SPARKLE_ACCOUNT:-custodian}
sign_kc=${CUSTODIAN_SIGN_KEYCHAIN:-}
sign_id=${CUSTODIAN_SIGN_IDENTITY:-}
out=build/Release
derived=build/DD
archive=$out/Custodian.xcarchive
app=$out/Custodian.app
install=false; resume=false
for arg in "$@"; do
  case $arg in
    --install) install=true ;;
    --resume) resume=true ;;
    *) print -u2 "unknown option $arg"; exit 2 ;;
  esac
done
mkdir -p $out

# Notarization credentials: the keychain profile by default, an API key file in the keychain-free path.
notary_auth=(--keychain-profile "$profile")
if [[ -n $sign_kc ]]; then
  [[ -f $sign_kc && -n $sign_id ]] || { print -u2 "CUSTODIAN_SIGN_KEYCHAIN needs an existing keychain file and CUSTODIAN_SIGN_IDENTITY (SHA-1)."; exit 2; }
  [[ -f ${CUSTODIAN_NOTARY_KEY:-} && -n ${CUSTODIAN_NOTARY_KEY_ID:-} && -n ${CUSTODIAN_NOTARY_ISSUER:-} ]] \
    || { print -u2 "The keychain path needs CUSTODIAN_NOTARY_KEY (a .p8 file), CUSTODIAN_NOTARY_KEY_ID and CUSTODIAN_NOTARY_ISSUER."; exit 2; }
  notary_auth=(--key "$CUSTODIAN_NOTARY_KEY" --key-id "$CUSTODIAN_NOTARY_KEY_ID" --issuer "$CUSTODIAN_NOTARY_ISSUER")
  if [[ -n ${CUSTODIAN_SIGN_KEYCHAIN_PW_FILE:-} ]]; then
    security unlock-keychain -p "$(<"$CUSTODIAN_SIGN_KEYCHAIN_PW_FILE")" "$sign_kc" || { print -u2 "Could not unlock $sign_kc."; exit 1; }
  fi
fi

# A dialog from SecurityAgent means something is asking for a keychain: stop at once (keychain path only).
no_prompt() {
  [[ -n $sign_kc ]] || return 0
  if pgrep -x SecurityAgent >/dev/null; then print -u2 "SecurityAgent is up (a keychain prompt). Stopping."; exit 3; fi
}

# Fails unless the given code was signed by the expected team.
check_team() {
  local signed=$(codesign -dv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p')
  [[ $signed == $team ]] || { print -u2 "$1 is signed by team ${signed:-none}, expected $team."; exit 1; }
}

# Every piece of code in the app: Developer ID, our team, hardened runtime. And the app itself sandboxed, without
# get-task-allow, still allowed to reach Sparkle's installer, and in its App Group (the assistants' port).
check_release_signatures() {
  local sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B" code
  for code in "$sparkle/XPCServices/Installer.xpc" "$sparkle/XPCServices/Downloader.xpc" "$sparkle/Autoupdate" \
      "$sparkle/Updater.app" "$app/Contents/Frameworks/Sparkle.framework" "$app/Contents/MacOS/custodian-mcp" "$app"; do
    [[ -e $code ]] || { print -u2 "Missing from the build: $code"; exit 1; }
    check_team "$code"
    [[ $(codesign -dv "$code" 2>&1) =~ 'flags=[^ ]*runtime' ]] || { print -u2 "$code is signed without the hardened runtime."; exit 1; }
    codesign -dv --verbose=2 "$code" 2>&1 | grep "^Authority=Developer ID Application" >/dev/null \
      || { print -u2 "$code is not signed with a Developer ID Application certificate."; exit 1; }
  done
  local entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
  [[ $entitlements =~ 'com\.apple\.security\.app-sandbox</key><true/>' ]] || { print -u2 "The app is not sandboxed."; exit 1; }
  [[ $entitlements =~ 'com\.apple\.security\.print</key><true/>' ]] || { print -u2 "The app lacks the print entitlement; every Print command would find no printers."; exit 1; }
  [[ ! $entitlements =~ 'get-task-allow' ]] || { print -u2 "The app carries get-task-allow (a development signature)."; exit 1; }
  [[ $entitlements =~ "aszeremeta\.CustodianApp-spks" ]] || { print -u2 "The app lacks Sparkle's installer mach-lookup exception."; exit 1; }
  [[ $entitlements =~ "$team\.aszeremeta\.CustodianApp<" ]] || { print -u2 "The app lacks its App Group; assistants couldn't reach it."; exit 1; }
  # The library is local only: CloudKit's account-change reset once emptied it (2026-11-30).
  [[ ! $entitlements =~ 'icloud|aps-environment' ]] || { print -u2 "The app carries iCloud or push entitlements; the library must never sync through CloudKit."; exit 1; }
  local helper=$(codesign -d --entitlements - --xml "$app/Contents/MacOS/custodian-mcp" 2>/dev/null)
  [[ ! $helper =~ 'get-task-allow' ]] || { print -u2 "custodian-mcp carries get-task-allow (a development signature)."; exit 1; }
}

# Sparkle verifies every update against SUPublicEDKey. A build whose key isn't the keychain's could never be updated.
check_sparkle_key() {
  if [[ -n $sign_kc ]]; then
    # The Sparkle private key is in the login keychain, which this path never touches: compare with a known key.
    local built=$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$app/Contents/Info.plist")
    local known=${CUSTODIAN_SPARKLE_PUBKEY:-$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" /Applications/Custodian.app/Contents/Info.plist 2>/dev/null || true)}
    if [[ -z $known ]]; then print "Note: no known Sparkle public key to compare with (set CUSTODIAN_SPARKLE_PUBKEY); skipped. Built: $built"; return 0; fi
    [[ $built == $known ]] || { print -u2 "SUPublicEDKey in the app ($built) is not the known key ($known)."; exit 1; }
    print "SUPublicEDKey matches the known key (login keychain not read)."
    return 0
  fi
  local tools=$derived/SourcePackages/artifacts/sparkle/Sparkle/bin
  local built=$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$app/Contents/Info.plist")
  local keychain=$("$tools/generate_keys" --account "$account" -p 2>/dev/null || true)
  [[ -n $keychain ]] || { print -u2 "No Sparkle key in the keychain under account '$account'; run Scripts/sparkle-key.sh create."; exit 1; }
  [[ $built == $keychain ]] || { print -u2 "SUPublicEDKey in the app ($built) is not the keychain's key ($keychain)."; exit 1; }
}

if ! $resume; then
  # A release is built from committed sources and records which commit, so publish.sh tags exactly that one.
  if [[ -n "$(git status --porcelain --untracked-files=all)" && -z ${CUSTODIAN_ALLOW_DIRTY:-} ]]; then
    print -u2 "The working tree has uncommitted or untracked files: commit or remove them first."
    git status --short --untracked-files=all >&2
    exit 2
  fi

  print "Archiving (Release, team $team)…"
  rm -rf "$archive" "$out/export"
  if [[ -z $sign_kc ]]; then
    xcodebuild archive -project Custodian.xcodeproj -scheme Custodian -configuration Release \
      -derivedDataPath "$derived" -archivePath "$archive" -destination 'generic/platform=macOS' \
      -onlyUsePackageVersionsFromResolvedFile -allowProvisioningUpdates \
      DEVELOPMENT_TEAM=$team > "$out/archive.log" 2>&1 \
      || { grep -E "error:" "$out/archive.log" | sort -u; print -u2 "Archive failed; see $out/archive.log"; exit 1; }
  else
    # Manual signing with the dedicated keychain, no -allowProvisioningUpdates (that talks to the Apple ID in the
    # login keychain). Watched: if a keychain prompt appears, the xcodebuild started here is killed.
    no_prompt
    xcodebuild archive -project Custodian.xcodeproj -scheme Custodian -configuration Release \
      -derivedDataPath "$derived" -archivePath "$archive" -destination 'generic/platform=macOS' \
      -onlyUsePackageVersionsFromResolvedFile \
      DEVELOPMENT_TEAM=$team CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$sign_id" PROVISIONING_PROFILE_SPECIFIER= \
      OTHER_CODE_SIGN_FLAGS="--keychain $sign_kc --timestamp" > "$out/archive.log" 2>&1 &
    xb=$!
    while kill -0 $xb 2>/dev/null; do
      if pgrep -x SecurityAgent >/dev/null; then kill $xb 2>/dev/null; print -u2 "SecurityAgent is up (a keychain prompt); killed the archive."; exit 3; fi
      sleep 1
    done
    wait $xb || { grep -E "error:" "$out/archive.log" | sort -u; print -u2 "Archive failed; see $out/archive.log"; exit 1; }
  fi
  if grep -E "warning:" "$out/archive.log" | grep -v appintentsmetadataprocessor | sort -u | grep -q .; then
    grep -E "warning:" "$out/archive.log" | grep -v appintentsmetadataprocessor | sort -u >&2
    print -u2 "The release build has warnings; fix them first."; exit 1
  fi

  if [[ -n $sign_kc ]]; then
    # The archive already carries the Developer ID signature, hardened runtime and timestamp. A Developer ID
    # provisioning profile isn't needed (the installed app has none); the checks below stop the build if it were.
    print "Using the archive's Developer ID signature (no export)…"
    rm -rf "$app"
    ditto "$archive/Products/Applications/Custodian.app" "$app"
    # The archive signs Sparkle.framework as a whole but leaves its helpers ad-hoc; in the default path the export
    # re-signs them. Do what the export does: inside out, same identity, keeping each one's identifier and
    # entitlements, hardened runtime, timestamp, and Xcode's team-anchored designated requirement. Then the framework
    # and the app again, since their seals cover the helpers. Only codesign --keychain is used.
    no_prompt
    print "Re-signing Sparkle's helpers, the framework and the app with the Developer ID identity…"
    local_dr='=designated => anchor apple generic and identifier "$self.identifier" and ((cert leaf[field.1.2.840.113635.100.6.1.9] exists) or (certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "'$team'"))'
    app_entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
    sparkle_b="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
    for code in "$sparkle_b/XPCServices/Installer.xpc" "$sparkle_b/XPCServices/Downloader.xpc" "$sparkle_b/Autoupdate" \
        "$sparkle_b/Updater.app" "$app/Contents/Frameworks/Sparkle.framework" "$app"; do
      no_prompt
      codesign --force --keychain "$sign_kc" --sign "$sign_id" --timestamp -o runtime \
        --preserve-metadata=identifier,entitlements --generate-entitlement-der --requirements "$local_dr" "$code" \
        || { print -u2 "Re-signing $code failed."; exit 1; }
    done
    [[ $(codesign -d --entitlements - --xml "$app" 2>/dev/null) == $app_entitlements ]] \
      || { print -u2 "The app's entitlements changed when it was re-signed."; exit 1; }
  else
  cat > "$out/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>developer-id</string>
	<key>teamID</key><string>$team</string>
	<key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
  print "Exporting with Developer ID…"
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/export" \
    -exportOptionsPlist "$out/ExportOptions.plist" -allowProvisioningUpdates > "$out/export.log" 2>&1 \
    || { grep -E "error" "$out/export.log" | sort -u; print -u2 "Export failed; see $out/export.log"; exit 1; }
  rm -rf "$app"
  ditto "$out/export/Custodian.app" "$app"
  fi
  git rev-parse HEAD > "$out/built-from"

  codesign --verify --deep --strict --verbose=2 "$app"
  check_release_signatures
  check_sparkle_key
fi

version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$app/Contents/Info.plist")
no_prompt
print "Notarizing Custodian $version ($build)…"
if $resume && [[ -f "$out/.notary-id" ]]; then
  id=$(<"$out/.notary-id")
else
  ditto -c -k --keepParent "$app" "$out/Custodian-notarize.zip"
  id=$(xcrun notarytool submit "$out/Custodian-notarize.zip" "${notary_auth[@]}" --output-format json \
    | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
  print "$id" > "$out/.notary-id"
  rm -f "$out/Custodian-notarize.zip"
fi
print "Submission $id"
xcrun notarytool wait "$id" "${notary_auth[@]}" --timeout 2h
verdict=$(xcrun notarytool info "$id" "${notary_auth[@]}" --output-format json \
  | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])')
if [[ $verdict != Accepted ]]; then
  print -u2 "Notarization status: $verdict"
  xcrun notarytool log "$id" "${notary_auth[@]}" || true
  print -u2 "If it is still in progress, re-run with --resume."
  exit 1
fi
rm -f "$out/.notary-id"
xcrun stapler staple "$app"
xcrun stapler validate "$app"

# The designed installer window: the app beside an Applications alias (Scripts/make-dmg.sh).
dmg=$out/Custodian-$version.dmg
Scripts/make-dmg.sh "$app" "$version" "$dmg"
no_prompt
if [[ -n $sign_kc ]]; then
  codesign --force --timestamp --keychain "$sign_kc" --sign "$sign_id" "$dmg"
else
  identity=$(codesign -dv --verbose=2 "$app" 2>&1 | sed -n 's/^Authority=\(Developer ID Application:.*\)$/\1/p' | head -1)
  codesign --force --timestamp --sign "$identity" "$dmg"
fi
check_team "$dmg"
print "Notarizing $dmg…"
xcrun notarytool submit "$dmg" "${notary_auth[@]}" --wait --timeout 2h
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
spctl --assess --type execute -vv "$app"
spctl --assess --type open --context context:primary-signature -vv "$dmg"
print "$(<"$out/built-from") $(shasum -a 256 "$dmg" | cut -d' ' -f1)" > "$dmg.built-from"
print "Distributable: $dmg"

if $install; then
  if [[ -n $sign_kc ]] && [[ $(osascript -e 'application id "aszeremeta.CustodianApp" is running' 2>/dev/null) == true ]]; then
    print -u2 "Custodian is running; the keychain path won't quit it. Quit it, then: ditto '$app' /Applications/Custodian.app"; exit 1
  fi
  # aszeremeta.Custodian is the identifier builds up to 1.1 (2) carried; that
  # copy must be quit too, so the new one can copy its library on first launch.
  for bundle_id in aszeremeta.CustodianApp aszeremeta.Custodian; do
    running() { [[ $(osascript -e "application id \"$bundle_id\" is running" 2>/dev/null) == true ]] }
    if running; then
      print "Quitting Custodian ($bundle_id)…"
      osascript -e 'ignoring application responses' -e "tell application id \"$bundle_id\" to quit" \
        -e 'end ignoring' >/dev/null 2>&1 || true
      for _ in {1..60}; do running || break; sleep 0.5; done
      running && { print -u2 "Custodian is still running; quit it and run: ditto '$app' /Applications/Custodian.app"; exit 1; }
    fi
  done
  staged="/Applications/.Custodian-install-$$.app"
  ditto "$app" "$staged"
  codesign --verify --deep --strict "$staged"
  previous="/Applications/.Custodian-previous-$$.app"
  [[ ! -e /Applications/Custodian.app ]] || mv /Applications/Custodian.app "$previous"
  if ! mv "$staged" /Applications/Custodian.app; then
    [[ ! -e $previous ]] || mv "$previous" /Applications/Custodian.app
    print -u2 "Installation failed; the previous app is back in place."; exit 1
  fi
  rm -rf "$previous"
  print "Installed /Applications/Custodian.app"
fi
