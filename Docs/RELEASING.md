# Releasing Custodian

How a version of Custodian gets from `main` to every installed copy. Releases
are cut on the maintainer's Mac: the signing identity, the notarization
credentials and the Sparkle update key live in its keychain and never in the
repository or in CI.

## How updates reach users

- The app's `SUFeedURL` (in `Custodian-Info.plist`) is
  `https://github.com/szeremeta1/Custodian/releases/latest/download/appcast.xml`.
  GitHub serves that from whichever release is marked **Latest**, so every
  release carries the whole feed (`appcast.xml`) forward, plus its DMG.
- Sparkle checks the feed (daily if automatic checks are on), compares
  **build numbers** (`CFBundleVersion`), and offers anything newer.
- Three signatures protect an update: the app and DMG are Developer ID
  signed and notarized; the DMG is EdDSA-signed with the Sparkle key
  (`SUPublicEDKey`); and the appcast itself is EdDSA-signed
  (`SURequireSignedFeed`). A copy refuses anything that fails one.

## Rules that must never be broken

1. **Never lose the Sparkle private key.** Installed copies trust only
   `SUPublicEDKey`. Without the private key, no installed copy can ever be
   updated again. It lives in the login keychain (account `custodian`) and in
   the encrypted backup `Scripts/sparkle-key.sh backup` makes.
2. **Never change the bundle identifier (`aszeremeta.CustodianApp`) or the
   signing team (`7WMQ9ZV6V8`).** The library lives in the sandbox container
   that belongs to that identifier and team. A different one orphans it.
   (Builds up to 1.1 (2) used `aszeremeta.Custodian`, an App ID that can't be
   registered on this team. 1.1 (4) moved to `aszeremeta.CustodianApp` and
   copies the old container's library on first launch; see
   `LegacyContainerMigration`.)
3. **Build numbers only go up.** `CURRENT_PROJECT_VERSION` is a whole number,
   higher for every release. `publish.sh` refuses a build that isn't above
   every build in the feed.
4. **Never edit an uploaded `appcast.xml` by hand**, and never upload one that
   `publish.sh` didn't produce. Any edit breaks the feed's signature and every
   installed copy stops accepting updates.
5. **The Latest release must carry `appcast.xml`.** Never mark a release
   without one as Latest, and never delete the Latest release. A pre-release
   must be created with `--latest=false`.
6. **Never commit secrets**: no private keys, `.p8` API keys, passwords or
   tokens. `.gitignore` covers the key export names the scripts use.
7. **Releases come from `main`**, from a clean tree, after the full test suite
   passes with zero warnings.

## One-time setup on the release Mac

1. **Xcode 27**, signed in (Xcode → Settings → Accounts) with an Apple ID on
   team `7WMQ9ZV6V8` that can create Developer ID certificates. With
   automatic signing, `xcodebuild -exportArchive -allowProvisioningUpdates`
   uses or creates the Developer ID Application certificate and profile.
2. **Notarization credentials** in the keychain, from an App Store Connect API
   key (Users and Access → Integrations → Team Keys, role Developer):

   ```
   xcrun notarytool store-credentials custodian-notary-7WMQ9ZV6V8 \
     --key ~/path/AuthKey_XXXXXXXXXX.p8 --key-id XXXXXXXXXX --issuer xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ```

   Any notarytool profile for the same team works; point
   `CUSTODIAN_NOTARY_PROFILE` at it.
3. **Python 3.10 or later** as `python3` (`brew install python`). The DMG
   step installs dmgbuild, hash-pinned in `Scripts/dmgbuild-requirements.txt`,
   into `build/.venv` and uses it to lay out the installer window.
   macOS's own `/usr/bin/python3` is too old.
4. **GitHub CLI** signed in with access to the repository: `gh auth status`.
5. **The Sparkle key.** On the first release Mac only:

   ```
   Scripts/sparkle-key.sh create    # makes the key, writes SUPublicEDKey into Custodian-Info.plist
   Scripts/sparkle-key.sh backup    # encrypted image in iCloud Drive and ~/Documents
   ```

   Commit `Custodian-Info.plist` to `main`. On a later Mac, restore the key
   from the backup instead: `Scripts/sparkle-key.sh restore <key file>`.
   Never run `create` when a key already exists elsewhere.

## Cutting a release

1. **Version.** In `Custodian.xcodeproj` (every target, Debug and
   Release), set `MARKETING_VERSION` (e.g. `1.2`) and raise
   `CURRENT_PROJECT_VERSION` by one.
2. **Notes.** Add a section to `CHANGELOG.md` and write
   `Docs/releases/<version>.md`: what a user notices, in plain words. Sparkle
   shows it in the update window, and it becomes the GitHub release text.
3. **Check.** Full test suite and a build with zero warnings. If the release
   changes the SwiftData schema, the migration test must exist and pass, and
   the release notes must tell users to back up first.
4. **Merge** to `main` and push. `git checkout main && git pull`.
5. **Build, sign, notarize, staple, DMG:**

   ```
   Scripts/release.sh            # add --install to replace /Applications/Custodian.app too
   ```

   It archives the Release build for team `7WMQ9ZV6V8`, exports it with
   Developer ID, checks every signature (team, hardened runtime, sandbox,
   no `get-task-allow`, Sparkle's helpers, the `custodian-mcp` helper, and
   the App Group the assistants' port needs), checks that `SUPublicEDKey`
   matches the keychain's key, notarizes and staples the app, builds
   `build/Release/Custodian-<version>.dmg` with the designed installer window
   (`Scripts/make-dmg.sh`), signs, notarizes and staples it,
   and runs Gatekeeper's assessment on both. If notarization times out, run
   `Scripts/release.sh --resume`.

   To check the installer window alone, without a release build, run
   `Scripts/make-dmg.sh <any Custodian.app> <version> <out.dmg>` and open the
   image. It makes an unsigned DMG and never opens Finder itself.
6. **Smoke test** the built app (`build/Release/Custodian.app` or the
   installed copy): it opens the library, Settings → General shows Software
   Update, and About shows the new version and build.
7. **Publish:**

   ```
   Scripts/publish.sh Docs/releases/<version>.md
   ```

   It refuses unless the DMG is the one `release.sh` made from a commit on
   `origin/main`; downloads the current feed from the Latest release;
   refuses a build number that isn't higher; generates and EdDSA-signs the
   new feed with the release notes embedded; verifies the new entry and the
   feed signature; tags `v<version>` on the built commit; and creates the
   GitHub release (Latest) with the DMG and `appcast.xml`.
8. **Verify:**

   ```
   curl -sL https://github.com/szeremeta1/Custodian/releases/latest/download/appcast.xml | head -40
   ```

   The newest `<item>` names the new version and build and has an
   `sparkle:edSignature`. On a Mac with the previous version, Custodian →
   Check for Updates… offers the new one and installs it.

## Troubleshooting

- **"The app lacks its App Group."** The export must keep the
  `com.apple.security.application-groups` entitlement
  (`7WMQ9ZV6V8.aszeremeta.CustodianApp`); without it, AI assistants can't
  reach the app. It is team-prefixed, so it needs no provisioning profile,
  but the archive must be signed for team `7WMQ9ZV6V8`.

- **"The app carries iCloud or push entitlements."** Custodian is local
  only since 1.3.1 (CloudKit's account-change reset emptied a library on
  2026-11-30), and the iCloud and push capabilities were removed from the
  target. Remove whichever came back into `Custodian.entitlements`; never
  re-add them. With neither, a Developer ID export needs no provisioning
  profile.
- **"SUPublicEDKey … is not the keychain's key."** The keychain holds a
  different key than the one the app trusts. Restore the right key from the
  backup; never "fix" it by changing `SUPublicEDKey` once a release is out.
- **"Build N is not above build M in the appcast."** Raise
  `CURRENT_PROJECT_VERSION` above M, commit, and run `release.sh` again.
- **"Can't download appcast.xml from the latest release."** Check
  `gh auth status` and the network; `publish.sh` stops rather than publish a
  feed that drops older versions.
- **A bad release is out.** Don't delete it. Fix forward: raise the build
  number and publish a new release, which becomes Latest and carries the
  feed.
