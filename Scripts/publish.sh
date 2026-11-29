#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Custodian: publishes a notarized build from Scripts/release.sh as a GitHub release with a signed Sparkle appcast,
# so installed copies update themselves.
#
#   Scripts/publish.sh <release-notes.md>
#
# The app's SUFeedURL is .../releases/latest/download/appcast.xml, so the newest release always serves the feed, and
# every release carries the whole feed forward. Never mark another release as Latest unless it has appcast.xml: a
# Latest release without one breaks every installed copy's update check. Never edit an uploaded appcast.xml by hand:
# the feed is EdDSA-signed (SURequireSignedFeed) and any edit breaks the signature for every installed copy.
#
# Environment: CUSTODIAN_SPARKLE_ACCOUNT (default custodian), CUSTODIAN_REPO (default szeremeta1/Custodian).
set -euo pipefail
cd "$(dirname $0)/.."

repo=${CUSTODIAN_REPO:-szeremeta1/Custodian}
account=${CUSTODIAN_SPARKLE_ACCOUNT:-custodian}
out=build/Release
notes=${1:?usage: Scripts/publish.sh <release-notes.md>}
[[ -f $notes ]] || { print -u2 "No release notes at $notes."; exit 1; }
app=$out/Custodian.app
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$app/Contents/Info.plist")
dmg=$out/Custodian-$version.dmg
tools=build/DD/SourcePackages/artifacts/sparkle/Sparkle/bin
[[ -x $tools/generate_appcast ]] || { print -u2 "No Sparkle tools in $tools; run Scripts/release.sh first."; exit 1; }
[[ -f $dmg ]] || { print -u2 "Missing $dmg; run Scripts/release.sh first."; exit 1; }
xcrun stapler validate "$dmg" >/dev/null || { print -u2 "$dmg is not notarized and stapled."; exit 1; }

# The tag goes on the commit this DMG was built from, checked against the DMG's hash.
provenance=( $(cat "$dmg.built-from" 2>/dev/null || true) )
built=${provenance[1]:-} dmg_sha=${provenance[2]:-}
[[ -n $built && -n $dmg_sha ]] || { print -u2 "$dmg.built-from is missing; run Scripts/release.sh again."; exit 1; }
[[ "$(shasum -a 256 "$dmg" | cut -d' ' -f1)" == "$dmg_sha" ]] \
  || { print -u2 "$dmg isn't the DMG release.sh made from $built; run Scripts/release.sh again."; exit 1; }
git merge-base --is-ancestor "$built" origin/main 2>/dev/null \
  || { print -u2 "Commit $built is not on origin/main. Releases are cut from main (git fetch first)."; exit 1; }

feed=$out/appcast
rm -rf "$feed" && mkdir -p "$feed"
cp "$dmg" "$feed/"
# Carry the existing feed forward so older versions stay listed. Only "no release yet" or "no appcast.xml on the
# latest release" means there is nothing to carry; any other failure stops here rather than publish a short feed.
if ! download_error=$(gh release download --repo "$repo" --pattern appcast.xml --dir "$feed" 2>&1 >/dev/null); then
  case $download_error in
    (*"release not found"*|*"no assets match the file pattern"*|*"no assets to download"*)
      print "No existing appcast; starting a new one." ;;
    (*)
      print -u2 "Can't download appcast.xml from the latest release of $repo, so nothing is published:"
      print -u2 -r -- "  ${download_error:-gh release download failed without a message}"
      exit 1 ;;
  esac
fi

# Sparkle compares build numbers (CFBundleVersion): refuse a build that isn't above every build already in the feed.
/usr/bin/python3 - "$build" "$feed/appcast.xml" <<'PY' || exit 1
import os, re, sys
build, path = int(sys.argv[1]), sys.argv[2]
text = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
builds = [int(v) for v in re.findall(r"<sparkle:version>\s*(\d+)\s*</sparkle:version>", text)]
if builds and build <= max(builds):
    sys.exit(f"Build {build} is not above build {max(builds)} in the appcast, so Sparkle would never offer it. "
             f"Raise CURRENT_PROJECT_VERSION above {max(builds)} and run Scripts/release.sh again.")
PY

# Sparkle shows HTML release notes placed beside the archive (embedded into the feed below).
/usr/bin/python3 - "$notes" "$feed/Custodian-$version.html" <<'PY'
import html, re, sys
lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
out, depth, in_code = [], 0, False
def inline(t):
    t = html.escape(t)
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<i>\1</i>", t)
    t = re.sub(r"`(.+?)`", r"<code>\1</code>", t)
    return re.sub(r"\[(.+?)\]\((.+?)\)", r'<a href="\2">\1</a>', t)
def close_to(level):
    global depth
    while depth > level: out.append("</ul>"); depth -= 1
for line in lines:
    if line.startswith("```"):
        in_code = not in_code; out.append("<pre>" if in_code else "</pre>"); continue
    if in_code:
        out.append(html.escape(line)); continue
    m = re.match(r"^( *)[-*] (.*)$", line)
    if m:
        level = len(m.group(1)) // 2 + 1
        close_to(level)
        while depth < level: out.append("<ul>"); depth += 1
        out.append(f"<li>{inline(m.group(2))}</li>"); continue
    close_to(0)
    if line.startswith("#"): out.append(f"<h3>{inline(line.lstrip('#').strip())}</h3>")
    elif line.strip(): out.append(f"<p>{inline(line)}</p>")
close_to(0)
open(sys.argv[2], "w", encoding="utf-8").write(
    "<!doctype html><meta charset=utf-8><style>body{font:13px -apple-system;}code{font:12px ui-monospace}</style>\n"
    + "\n".join(out))
PY

# generate_appcast can't read the keychain key without a prompt from a non-interactive shell, so hand it a private
# copy, removed on exit.
keydir=$(mktemp -d)
trap 'rm -P "$keydir"/key 2>/dev/null; rmdir "$keydir"' EXIT
"$tools/generate_keys" --account "$account" -x "$keydir/key" >/dev/null
trusted_key=$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$app/Contents/Info.plist")
[[ "$("$tools/generate_keys" --account "$account" -p)" == "$trusted_key" ]] \
  || { print -u2 "The keychain's Sparkle key doesn't match SUPublicEDKey; installed copies would reject this update."; exit 1; }

"$tools/generate_appcast" --ed-key-file "$keydir/key" \
  --download-url-prefix "https://github.com/$repo/releases/download/v$version/" \
  --link "https://github.com/$repo/releases/latest" --embed-release-notes --maximum-deltas 0 \
  -o "$feed/appcast.xml" "$feed"

# generate_appcast only warns when it can't sign, so check this release's entry and the feed signature.
/usr/bin/python3 - "$feed/appcast.xml" "Custodian-$version.dmg" <<'PY' || { print -u2 "The appcast entry for $version is not EdDSA-signed."; exit 1; }
import sys, xml.etree.ElementTree as ET
signature = "{http://www.andymatuschak.org/xml-namespaces/sparkle}edSignature"
sys.exit(0 if any(e.get("url", "").endswith("/" + sys.argv[2]) and e.get(signature)
                  for e in ET.parse(sys.argv[1]).iter("enclosure")) else 1)
PY
"$tools/sign_update" --ed-key-file "$keydir/key" --verify "$feed/appcast.xml" \
  || { print -u2 "appcast.xml is not validly signed; installed copies would refuse every future update."; exit 1; }

if ! git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
  git tag -a "v$version" -m "Custodian $version" "$built"
fi
[[ "$(git rev-parse "v$version^{commit}")" == "$built" ]] \
  || { print -u2 "Tag v$version doesn't point at the commit this app was built from ($built)."; exit 1; }
git push -q origin "v$version"
gh release create "v$version" "$dmg" "$feed/appcast.xml" --repo "$repo" --verify-tag --latest \
  --title "Custodian $version" --notes-file "$notes"
print "Published https://github.com/$repo/releases/tag/v$version"
