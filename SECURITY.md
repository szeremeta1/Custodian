# Security

Custodian holds sensitive material: requests about people and incidents,
agency correspondence, and records obtained under OPRA and FOIA. This page
says how to report a security problem and what the app does and does not
protect.

## Reporting a problem

Report a suspected vulnerability privately: on the repository's
**Security** tab, choose **Report a vulnerability**. Do not open an issue or
pull request that describes it, and do not attach real library data, correspondence or
requester details to a report; reproduce with the DEBUG demo library
(`-demoData`, see [CONTRIBUTING.md](CONTRIBUTING.md#the-demo-library))
where you can.

Include the Custodian version and build (Custodian → About), the macOS
version, what an attacker could do, and steps to reproduce.

## Supported versions

Only the latest release receives fixes. Fixes ship as a normal update:
installed copies update themselves through Sparkle.

## Security model

**Sandbox and runtime.** The app runs in the App Sandbox with the hardened
runtime. Its only file access beyond its own container is to files and
folders the user picks in an open or save panel (user-selected read/write),
kept across launches as security-scoped bookmarks: referenced attachments,
the records register and the Hub folder.

**Network.** The app has no analytics or telemetry. It holds the outgoing
network entitlement for one feature: **Settings → Agencies → Refresh from
FOIA.gov**, a read-only download of FOIA.gov's public agency list
(`api.foia.gov`) that runs only when the user presses the button and sends
nothing but an API key (FOIA.gov's shared demo key, or the user's own
api.data.gov key, kept in the Keychain). Two other things use the network:
the software update check, which Sparkle's sandboxed downloader service
makes (it fetches the signed update feed from GitHub, sends no system
profile, and runs daily only if automatic checks are on in Settings →
General), and the optional iCloud sync, carried out by the system's
CloudKit service. Opening an agency portal or composing an email hands off
to the browser or mail app.

**Data at rest.** The library (SwiftData store, attachments, settings) lives
in the app's sandbox container and is protected by FileVault when FileVault
is on. Custodian does not add its own encryption layer; if one is ever
required, `PersistenceController` is the seam.

**App lock.** Settings → Security can require Touch ID or the account
password (LocalAuthentication, `.deviceOwnerAuthentication`) to open the
app. While locked, the main window, the Settings window and every menu
command are blocked. The lock is an interface gate, not encryption: anyone
with access to the user account and the container's files can read the
data without the app.

**iCloud sync.** Off by default. When it is turned on, the library is
mirrored to the user's private CloudKit database in the container
`iCloud.aszeremeta.CustodianApp` and is subject to the user's iCloud account
protections (including Advanced Data Protection, if enabled).

**Backups.** Settings → Storage & Sync → Back Up Now… writes one zip with
the database, attachments and settings. The zip is **not encrypted**:
store it somewhere you trust. Restoring stages the archive inside the
container and applies it on the next launch, before the library opens; the
replaced data is kept in a `PreRestore-<timestamp>` folder. Extraction runs
`/usr/bin/ditto` strictly inside the container.

**Updates.** Every release is signed with the maintainer's Developer ID
(team `7WMQ9ZV6V8`; `codesign -dv /Applications/Custodian.app` shows it)
and notarized by Apple; the DMG carries an EdDSA signature from the
project's update key (`SUPublicEDKey`), and the update feed is signed with
the same key (`SURequireSignedFeed`). Sparkle checks the archive's
signature before extracting it and refuses a tampered feed or update.

**Apple Intelligence.** The optional helpers use the on-device
FoundationModels framework; prompts and outputs stay on the Mac.

**Email files.** Dragged `.eml` messages are parsed for their headers and
first plain-text part; the original file is kept byte for byte, and
attachments inside it are not extracted or opened.

## Development hygiene

- Real libraries, correspondence and register rows never go into the
  repository, tests, screenshots or bug reports.
- Under XCTest the app opens an empty in-memory library, never a real store.
- The `-demoData` library exists only in DEBUG builds and never opens the
  real store.
- No third-party dependencies beyond Sparkle, which is pinned to an exact
  version in `Package.resolved`.
