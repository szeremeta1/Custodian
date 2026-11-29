#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Custodian: the Sparkle EdDSA key that signs every update. Installed copies accept only updates signed with it, so
# losing it means no installed copy can ever update again: back it up.
#
#   Scripts/sparkle-key.sh create   makes the key in the login keychain (account "custodian") if there is none, and
#                                   writes its public half into Custodian-Info.plist (SUPublicEDKey). Commit that.
#   Scripts/sparkle-key.sh backup   saves the private key into an AES-256 encrypted disk image (you choose its
#                                   password) in iCloud Drive and ~/Documents.
#   Scripts/sparkle-key.sh restore <key file>   imports a backed-up key on a new Mac.
#
# Needs Sparkle's tools, which appear after one build (Scripts/release.sh, or xcodebuild -derivedDataPath build/DD).
set -euo pipefail
cd "$(dirname $0)/.."
account=${CUSTODIAN_SPARKLE_ACCOUNT:-custodian}
tools=build/DD/SourcePackages/artifacts/sparkle/Sparkle/bin
if [[ ! -x $tools/generate_keys ]]; then
  print "Resolving Sparkle's tools…"
  xcodebuild -resolvePackageDependencies -project Custodian.xcodeproj -scheme Custodian -derivedDataPath build/DD >/dev/null
fi
[[ -x $tools/generate_keys ]] || { print -u2 "Sparkle tools not found in $tools."; exit 1; }

case ${1:-} in
  create)
    "$tools/generate_keys" --account "$account" >/dev/null
    public=$("$tools/generate_keys" --account "$account" -p)
    /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $public" Custodian-Info.plist
    print "SUPublicEDKey is $public (written to Custodian-Info.plist; commit it)."
    print "Now run: Scripts/sparkle-key.sh backup" ;;
  backup)
    public=$("$tools/generate_keys" --account "$account" -p)
    stamp=$(date +%Y-%m-%d)
    image="Custodian-Sparkle-Key-$stamp.dmg"
    icloud="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Custodian Backups"
    local_copy="$HOME/Documents/Custodian Backups"
    work=$(mktemp -d); chmod 700 "$work"
    trap 'rm -rf "$work"' EXIT
    mkdir "$work/payload"
    "$tools/generate_keys" --account "$account" -x "$work/payload/custodian-sparkle-private-key.txt"
    cat > "$work/payload/README.txt" <<TXT
Custodian: Sparkle EdDSA update-signing key
Backed up: $stamp
Keychain account: $account
Public key (must match SUPublicEDKey in Custodian-Info.plist): $public

Restore on a new Mac: Scripts/sparkle-key.sh restore custodian-sparkle-private-key.txt

Anyone with this key can sign updates that installed copies of Custodian will accept. Keep it private.
TXT
    print "Choose a password for the encrypted image (save it in the Passwords app)."
    hdiutil create -quiet -encryption AES-256 -fs APFS -volname "Custodian Sparkle Key" -srcfolder "$work/payload" "$work/$image"
    mkdir -p "$icloud" "$local_copy"
    cp "$work/$image" "$icloud/$image"
    cp "$work/$image" "$local_copy/$image"
    print "Encrypted backup saved to:\n  $icloud/$image\n  $local_copy/$image" ;;
  restore)
    "$tools/generate_keys" --account "$account" -f "${2:?usage: Scripts/sparkle-key.sh restore <key file>}"
    print "Restored. Public key: $("$tools/generate_keys" --account "$account" -p)" ;;
  *)
    print -u2 "usage: Scripts/sparkle-key.sh create | backup | restore <key file>"; exit 2 ;;
esac
