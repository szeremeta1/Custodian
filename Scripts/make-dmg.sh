#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Custodian: builds the installer disk image: the designed window with Custodian beside an Applications alias.
#
#   Scripts/make-dmg.sh <Custodian.app> <version> <output.dmg>
#
# Scripts/release.sh calls this, then signs, notarizes and staples the result. Run on its own (with any copy of the
# app, signed or not) it makes an unsigned DMG for checking the window. It never mounts the image or opens Finder.
#
# Layout: Scripts/dmg-settings.py. Artwork: Scripts/make-dmg-background.swift. Volume icon: Branding/Logos/Custodian.icns.
# dmgbuild runs from build/.venv, installed from the hash-pinned Scripts/dmgbuild-requirements.txt and reinstalled
# whenever those pins change.
set -euo pipefail
cd "$(dirname $0)/.."

app=${1:?usage: Scripts/make-dmg.sh <Custodian.app> <version> <output.dmg>}
version=${2:?usage: Scripts/make-dmg.sh <Custodian.app> <version> <output.dmg>}
dest=${3:?usage: Scripts/make-dmg.sh <Custodian.app> <version> <output.dmg>}
[[ -d $app && ${app:t} == Custodian.app ]] || { print -u2 "$app is not a Custodian.app."; exit 2; }

if ! cmp -s Scripts/dmgbuild-requirements.txt build/.venv/requirements.txt 2>/dev/null; then
  print "Installing dmgbuild (pinned) into build/.venv…"
  # dmgbuild 1.6 needs Python 3.10 or later; macOS's own /usr/bin/python3 is older, so this is Homebrew's (as for Vespertine).
  python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null \
    || { print -u2 "dmgbuild needs Python 3.10 or later as python3 (brew install python)."; exit 1; }
  rm -rf build/.venv
  python3 -m venv build/.venv
  build/.venv/bin/pip install -q --disable-pip-version-check --require-hashes --no-deps -r Scripts/dmgbuild-requirements.txt
  cp Scripts/dmgbuild-requirements.txt build/.venv/requirements.txt
fi

art=$(mktemp -d)
trap 'rm -rf "$art"' EXIT
swift Scripts/make-dmg-background.swift "$version" "$art" >/dev/null
# One TIFF holding both resolutions, so Finder draws the 2x picture on Retina displays and the 1x one elsewhere.
tiffutil -cathidpicheck "$art/background.png" "$art/background@2x.png" -out "$art/background.tiff" 2>/dev/null

mkdir -p "${dest:h}"
rm -f "$dest"
log="${dest:r}.dmgbuild.log"
if ! build/.venv/bin/dmgbuild -s Scripts/dmg-settings.py -D app="${app:A}" -D background="$art/background.tiff" \
    -D icon="${PWD}/Branding/Logos/Custodian.icns" "Custodian $version" "$dest" > "$log" 2>&1; then
  cat "$log" >&2
  print -u2 "dmgbuild failed; see $log"; exit 1
fi
[[ -f $dest ]] || { print -u2 "dmgbuild made no image; see $log"; exit 1; }
rm -f "$log"
print "Disk image: $dest"
