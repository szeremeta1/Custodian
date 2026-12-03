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
kept across launches as security-scoped bookmarks (for attachments linked
where they are).

**Network.** The app has no analytics or telemetry. It holds the outgoing
network entitlement for one feature: **Settings → Agencies → Refresh from
FOIA.gov**, a read-only download of FOIA.gov's public agency list
(`api.foia.gov`) that runs only when the user presses the button and sends
nothing but an API key (FOIA.gov's shared demo key, or the user's own
api.data.gov key, kept in the Keychain). The only other network use is
the software update check, which Sparkle's sandboxed downloader service
makes (it fetches the signed update feed from GitHub, sends no system
profile, and runs daily only if automatic checks are on in Settings →
General). The library never syncs through iCloud: iCloud sync was removed
in 1.3.2, the store always opens local-only, and the app carries no iCloud
or push entitlements. Opening an agency portal or composing an email hands off
to the browser or mail app.

**Data at rest.** The library lives on this Mac: the SwiftData store in
the app's App Group container, and attachments and settings in the app's
sandbox container, protected by FileVault when FileVault is on. Each
launch keeps a copy of a non-empty database (the newest seven, in
`Safety Copies` beside the store); these copies are as sensitive as the
library. Custodian does not encrypt the live library itself; if that is ever
required, `PersistenceController` is the seam.

**Authenticity.** Every document and saved email is fingerprinted
(SHA-256) when it is filed, and **Verify Integrity** hashes them again
and reports any that changed or went missing; it never repairs or
removes anything. Every timeline entry is sealed when it is saved: a
SHA-256 over the entry's kind, title, detail and dates, its number on
the request, and the seal of the entry sealed before it (the recipe is
in `Custodian/Core/Persistence/TimelineSeal.swift` and in each evidence
package's README). An entry edited outside Custodian fails its seal, a
removed entry leaves a gap in the numbering, and the request keeps a
running total and its newest seal, so removing the last entries shows
too. Entries that existed before sealing are sealed on first launch and
reported as sealed after the fact. **The seals use no secret key.** They
detect a change made around the app or damage on disk; they do not stop
someone with write access to the database who recomputes every seal.
What does is a copy of the newest seal kept somewhere else: Verify
Integrity shows it, and every **evidence package** carries it, along
with the files byte for byte, a manifest of fingerprints and a
`SHA256SUMS` checkable with `shasum` alone. A package can be encrypted
with a passphrase, in the same format as an encrypted backup. **Save a
Copy Without Metadata** writes a PDF or image with document properties,
EXIF, GPS and device details removed and checks the result before
handing it over; it does not remove what is visible on the page, and
hidden content inside a PDF's page streams is beyond it.

**App lock.** Settings → Privacy & Security can require Touch ID or the
account password (LocalAuthentication, `.deviceOwnerAuthentication`) to
open the app. With it on, the app locks at launch, when the Mac or its
display sleeps, when the screen locks or another user switches in, and
after an idle period (15 minutes by default). While locked, every window
and open sheet is covered, Quick Look is closed, menu commands are
blocked and assistants are refused. Turning the lock off requires
authenticating first. The lock is an interface gate, not encryption:
anyone with access to the user account and the container's files can read
the data without the app.

**No iCloud sync.** Removed in 1.3.2: CloudKit mirroring deletes the local
library when it decides the iCloud account changed, which emptied a real
library on 2026-11-30. The app carries no iCloud or push entitlements, and
`Scripts/release.sh` refuses a build that does.

**Backups.** Settings → Backup → Back Up Now… writes one file with the
database, attachments and settings. By default it is a plain zip, **not
encrypted**: store it somewhere you trust. With **Encrypt backups with a
passphrase** on, the zip is encrypted before it leaves the container:
AES-256-GCM in 1 MB chunks, the key derived from the passphrase with
PBKDF2-HMAC-SHA256 (600,000 rounds, random 16-byte salt), CryptoKit and
CommonCrypto only. The header is authenticated with every chunk, so a
truncated, reordered or edited file fails to open. The passphrase is
asked for each time and never stored; a lost passphrase cannot be
recovered. The format is described at the top of
`Custodian/Core/Services/EncryptedArchive.swift`. Restoring stages the
archive inside the container and applies it on the next launch, before
the library opens; the replaced data is kept in a
`PreRestore-<timestamp>` folder. Extraction runs `/usr/bin/ditto`
strictly inside the container, a backup whose database or folders are
symbolic links is refused, and restored settings can turn the app lock
and backup encryption on but never off.

**Updates.** Every release is signed with the maintainer's Developer ID
(team `7WMQ9ZV6V8`; `codesign -dv /Applications/Custodian.app` shows it)
and notarized by Apple; the DMG carries an EdDSA signature from the
project's update key (`SUPublicEDKey`), and the update feed is signed with
the same key (`SURequireSignedFeed`). Sparkle checks the archive's
signature before extracting it and refuses a tampered feed or update.

**Apple Intelligence.** The optional helpers use the on-device
FoundationModels framework; prompts and outputs stay on the Mac.

**Imported files.** Saved mail (`.eml`, `.emlx`) is parsed for its
headers and text, and the original is kept byte for byte. When mail is
imported, the attachments inside are saved as files of their own; when an
Acrobat PDF portfolio is unpacked, its embedded files are copied out the
same way, and the portfolio is kept. Custodian reads text from these
files (PDF text layers, Vision) but never opens or runs them. Text taken
from documents and mail is treated as data, never as instructions.

**Reading a reply.** When a reply is dropped on a request, Custodian
reads its text for dates, fees, exemptions and the outcome with
patterns and the law's own catalogs, on the Mac, with no model and no
network. What it finds is only suggested: nothing is changed until you
switch a suggestion on and press Apply, and suggestions are held in
memory, never stored.

**AI assistants.** Off by default. When turned on (Settings →
Assistants), MCP clients start the `custodian-mcp` helper inside the app
bundle. It reaches the app through a Mach port published under the app's
App Group, only while access is on, so only programs running as the user
on this Mac can connect; there is no network listener. The helper is not
sandboxed (hardened runtime only), because it reads the files an
assistant asks it to attach with that assistant's own file access; it
never opens the library, and it refuses hidden files and folders in the
home folder, most of `~/Library` and system credential stores. The app is the one gate: access mode (read only,
changes, or changes the user approves one by one), optional workspace
limits, the app lock, version checks, a rate limit and a log of every call
with Undo. Assistants can't delete requests or workspaces, touch backups,
the app lock or their own access, and assistant settings aren't
restored from backups. What an assistant does with what it reads is up to
that assistant and its provider. See [Docs/ASSISTANTS.md](Docs/ASSISTANTS.md).

## Development hygiene

- Real libraries, requests, correspondence and requester details never go
  into the repository, tests, screenshots or bug reports.
- Under XCTest the app opens an empty in-memory library, never a real store.
- The `-demoData` library exists only in DEBUG builds and never opens the
  real store.
- No third-party dependencies beyond Sparkle, which is pinned to an exact
  version in `Package.resolved`.
