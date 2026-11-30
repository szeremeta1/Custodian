<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Branding/Header/header-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="Branding/Header/header-light.png">
  <img alt="Custodian — Public records, kept in order." src="Branding/Header/header-light.png" width="800">
</picture>

<br>

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-2F6FED?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-0B1F3F?style=flat-square&logo=swift&logoColor=white)
![One dependency: Sparkle](https://img.shields.io/badge/dependencies-Sparkle%20only-30D158?style=flat-square)
![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-8E8E93?style=flat-square)

<br>

[![Download for macOS](https://img.shields.io/badge/Download-for%20macOS-2F6FED?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/szeremeta1/Custodian/releases/latest)

</div>

---

## Overview

Custodian is a native macOS application for managing public records requests
under the New Jersey Open Public Records Act (OPRA) and the federal Freedom
of Information Act (FOIA). It is architected so further jurisdictions
(PA RTKL, NY FOIL, …) are additions, not rewrites.

It is offline-first, sandboxed, and built entirely on Apple frameworks:
SwiftUI, SwiftData, Swift Charts, Vision, PDFKit, UserNotifications, and
LocalAuthentication. The one third-party dependency is
[Sparkle](https://sparkle-project.org), for software updates.

Custodian is free software under the GNU General Public License, version 3
or later.

Custodian tracks each request from draft to resolution, computes the
statutory clock for the governing law, drafts the letters, files the
responses and correspondence, and shows the whole practice at a glance.

## Features

### Requests & deadlines

- **Requests** — full lifecycle tracking: draft → submitted → acknowledged →
  extension → response → resolution (completed, no responsive records,
  denied, withdrawn) → appealed/litigation, with a configurable status
  catalog and an automatic chronological timeline that stays correctly
  ordered even for backdated, historical requests.
- **Deadline engine** — OPRA's seven-business-day clock computed with New
  Jersey's legal holiday calendar (including NJ's third-Friday Juneteenth and
  weekend observation shifts), extension and manual-override support,
  overdue highlighting, countdowns, and scheduled macOS notifications.
- **OPRA 2024 reform (P.L. 2024, c. 16)** — the statutory extension tracks
  are first-class: 14 business days for redaction, 21 for records in
  storage, 14 for commercial requests, each computed from the submission
  date on the NJ calendar. The extension sheet records when the custodian's
  notice arrived; notice after the original seven-day window is flagged on
  the timeline and in the inspector as deemed-denial evidence. The request
  editor lints drafts against the new specificity rules — correspondence
  requests (named people/titles + subject + discrete time period), camera
  footage (specific incident or date and window), the anonymous-request
  appeal tradeoff, and commercial certification — before they go out.
- **Correspondence tripwire** — filing an .eml (or OCR finishing on a
  scanned letter) scans incoming mail for "still interested" checks,
  scope-narrowing demands, and administrative-closure threats. A hit logs
  a flagged timeline event, fires an immediate notification, and a seeded
  Still-Interested Response template (objecting to sub-30-working-day
  windows and demanding an estimated completion date) answers it.
- **Exemption ledger** — record each exemption an agency cites (curated
  catalogs for OPRA and FOIA (b)(1)–(b)(9), free-form for the rest) on the
  request; claims link automatically to the appeal that challenges them
  and settle when the decision is recorded. The dashboard rolls up how
  often each exemption is cited and your personal win rate challenging it.
- **Appeals** — challenge a denial in either OPRA venue: the Government
  Records Council (no fixed window) or the Superior Court of New Jersey
  (45-day limitations period under *Mason v. Hoboken*, tracked as a
  calendar-day filing countdown in the list, detail card, Up Next, and
  notifications). Draft the GRC denial-of-access complaint from a seeded
  template, mark the appeal filed with its docket number, record the
  decision, and move the request forward — every step on the timeline.
- **Generator** — turns templates into finished request letters and
  certifications (standard OPRA letter, commercial-use certification,
  criminal-conviction certification under N.J.S.A. 47:1A-2.2, follow-up),
  with live preview, PDF export, email hand-off, and filing back onto the
  request.
- **Fee-waiver assistant** — the FOIA fee-waiver template walks the DOJ
  six-factor public-interest test point by point, and a Special Service
  Charge Challenge template demands the written itemization that the 2024
  presumption of reasonableness cannot survive without.
- **Email** — compose through Apple Mail, Outlook, or the system default;
  file correspondence by dragging `.eml` messages onto a request.
- **Agencies & contacts** — reusable directory of custodians, municipalities,
  and counties, with separate phone and fax lines (fax remains a first-class
  OPRA submission channel).
- **Search** — ⌘K command palette and a full Search section covering
  requests, agencies, contacts, attachments (including OCR text), emails,
  notes, and templates, with structured filters.
- **Keyboard** — ⌘N new request, ⌘K search everything, ⌘1–⌘9 for the
  sidebar sections, Delete and Space where you'd expect them; the full
  list is in the [user guide](Docs/USER-GUIDE.md#keyboard-shortcuts).
- **Apple Intelligence** — on-device, free, private (nothing leaves the
  Mac), and automatically hidden on Macs without it: autofill request
  fields from a plain-English description, draft follow-ups for overdue
  requests, refine generated letters, and auto-map spreadsheet columns
  during import. Every AI affordance is marked with the `sparkles` symbol.

### Law engine (OPRA / FOIA)

Everything jurisdiction-specific (deadlines, terminology, validation rules,
forms, appeal venues and guidance) lives in `PublicRecordsLaw` providers.
Two ship today: NJ OPRA and federal FOIA. OPRA and FOIA requests live side
by side — per workspace, per agency, per request — with the right clock,
letters, and appeal routes for each.

| | NJ OPRA | Federal FOIA |
| --- | --- | --- |
| Response clock | 7 business days, NJ legal holiday calendar | 20 working days, OPM federal holiday calendar |
| Juneteenth | Third Friday in June | June 19 |
| Extension | 2024 statutory tracks: 14 business days (redaction), 21 (storage), 14 (commercial) | One-time 10-working-day "unusual circumstances" extension, via the existing extension flow |
| Appeal venues | Government Records Council (no fixed window); Superior Court (45-day limitations period) | Agency administrative appeal (90-day statutory floor); OGIS mediation; federal district court (no fixed deadline) |
| Exemption catalog | OPRA categories | (b)(1)–(b)(9) |

- **Federal FOIA** — requester fee categories with statutory letter
  language, expedited-processing requests with certified justification, a
  "Referred to Another Agency" status for inter-agency referrals, and
  appeal venues whose notes explain the unsettled 6-year analogy for
  district court rather than pretending precision. Research brief with
  sources: [Docs/FOIA.md](Docs/FOIA.md).
- **Federal agency directory** — all 409 federal FOIA offices from
  FOIA.gov's agency list, bundled as data and imported only through an
  explicit "Add Federal Agencies…" browser: intake email and address,
  portal or FOIA.gov request form, public liaison, median processing days
  and, for 319, the agency's own appeal window and office from its FOIA
  regulations. Each record cites its source and retrieval date;
  portal-only intake (all of DHS since January 2026) is flagged. An
  opt-in **Refresh from FOIA.gov** in Settings updates it. Picking a
  federal agency automatically makes the request a FOIA request.
- **Filing Helper** — each answer FOIA.gov and agency portals ask for,
  with its own Copy button, plus buttons that open the agency's FOIA.gov
  form, its portal or a new email. Nothing is submitted for you.

### Documents & OCR

- **Documents** — a visual library of every document obtained through
  requests: real Quick Look thumbnails, workspace and kind filters,
  space-bar preview, and a context-menu jump back to the owning request.
  Emails stay with their request's correspondence.
- **Attachments** — copy-in or reference-in-place storage, Quick Look,
  drag & drop, and automatic text extraction (PDFKit text layers + Vision
  OCR for scans) feeding universal search.

### Dashboard & reports

- **Dashboard** — open/due/overdue counts, response-time, denial and appeal
  rates, fees paid, monthly volume, and top agencies in native Swift Charts,
  with a status legend, hover-to-inspect charts, and per-metric detail
  captions (median response, outstanding fees, outcome mix).
- **Reports** — summary, by-agency, fee-ledger, and monthly reports, each
  exportable as CSV and PDF; the summary report also exports Excel-CSV,
  JSON, and Markdown.

### Workspaces

- **Workspaces** — organize requests into matters (police incident,
  litigation, municipal requests, …) with instant switching from the
  sidebar; requests can be moved between workspaces at any stage. Each
  workspace has a default governing law.

### Import & backup

- **Import** — CSV and JSON with a column-mapping UI, auto-guessed (or
  AI-suggested) mappings, and full historical fidelity: submitted, due,
  and completed dates, fees paid, and statuses all land with correctly
  backdated timelines and parseable statistics.
- **Backup & restore** — Settings → Storage & Sync backs the whole library
  (database, attachments, settings) up into a single zip, and restores from
  one: the restore is staged, applied on relaunch before the store opens,
  and the replaced data is kept in a PreRestore safety folder. Hand-made
  copies of the container restore the same way.
- **iCloud sync** — the iCloud capability is live: the app signs with
  CloudKit entitlements for the container `iCloud.aszeremeta.CustodianApp`,
  and the schema is fully CloudKit-compatible (all relationships optional,
  defaults everywhere, no unique constraints). Flip **Settings → Storage &
  Sync → Sync with iCloud** and relaunch to enable mirroring; leave it off
  and Custodian stays purely local. If CloudKit is ever unavailable (no
  account signed in, network issues at first setup), the app logs the
  downgrade and opens the local store — sync is strictly additive.

### Security & app lock

- Sandboxed container and hardened runtime, with FileVault for data at
  rest, plus an app lock gated by Touch ID / account password.

### AI assistants (MCP)

- **Assistants** — Claude, Codex and any other MCP client can read your
  requests, deadlines, agencies and documents, and (if you allow it)
  record responses, fees, extensions, notes and status changes. Off by
  default and read only until you choose otherwise; optionally limited to
  chosen workspaces, or with every change waiting for your approval.
  Window → Assistant Activity logs every call with one-click Undo.
  Custodian never sends, files or pays anything. See
  [Docs/ASSISTANTS.md](Docs/ASSISTANTS.md).

### Import and export

- **File → Import Requests from CSV…** reads a spreadsheet saved as CSV
  (or a JSON file), guesses which column is the title, agency, filed date,
  due date, status, confirmation number and notes, shows how many requests
  are new, and imports them with a backdated timeline. Importing the same
  file again never makes duplicates: a row is skipped when its confirmation
  number, or its title with the same agency and filed date, is already in
  Custodian.
- **File → Export Requests…** writes CSV (plain or Excel-flavored), JSON or
  Markdown, for everything or one workspace.

## Screenshots

Captured from the built-in demo library: every agency, person and record
shown is invented. Images follow your GitHub theme (light or dark).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/dashboard-dark.png">
  <img alt="Dashboard: Up Next deadlines, stat cards, charts and the exemption ledger" src="Docs/Screenshots/dashboard.png">
</picture>

<table>
  <tr>
    <td width="50%">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/requests-dark.png">
  <img alt="All Requests with deadline and follow-up badges, and a request's tracking card" src="Docs/Screenshots/requests.png">
</picture>

**All Requests** — deadline and follow-up badges; filter, sort and
group by workspace.

</td>
    <td width="50%">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/request-detail-dark.png">
  <img alt="A denied request under appeal at the Government Records Council, with the inspector" src="Docs/Screenshots/request-detail.png">
</picture>

**Request detail** — lifecycle actions, the appeal card, tracking, and the
inspector.

</td>
  </tr>
  <tr>
    <td width="50%">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/documents-dark.png">
  <img alt="Document library with Quick Look thumbnails and kind filters" src="Docs/Screenshots/documents.png">
</picture>

**Documents** — every record obtained, with Quick Look thumbnails and
text recognition feeding search.

</td>
  </tr>
</table>

To regenerate them, run `Scripts/capture-screenshots.sh` (see
[CONTRIBUTING.md](CONTRIBUTING.md#the-demo-library)).

## Requirements

- macOS 15 or later (deployment target 15.0)
- Apple Intelligence features need a Mac and macOS version that support the
  FoundationModels framework (macOS 26+); they are hidden elsewhere
- Xcode 27 to build (Swift 6 language mode, default MainActor isolation)

## Install

**Download.** Get the notarized DMG from
[Releases](https://github.com/szeremeta1/Custodian/releases/latest), open it,
and drag Custodian to Applications.

**Updates.** Custodian updates itself through Sparkle. **Settings → General →
Software Update** chooses between checking automatically (daily) and
checking only when you choose **Custodian → Check for Updates…**, and
whether a found update installs on its own. Every update is signed twice:
with the project's Developer ID (and notarized by Apple) and with its
EdDSA update key, and the update feed itself is signed, so a tampered
download or feed is refused.

**Build from source.**

1. Clone the repository and open `Custodian.xcodeproj` in Xcode 27.
2. Select the `Custodian` scheme and a "My Mac" destination.
3. In Signing & Capabilities, choose your own team (the project names the
   maintainer's). The iCloud capability needs a team that owns the container
   `iCloud.aszeremeta.CustodianApp`; without it, remove the iCloud capability
   or change the container identifier, and leave iCloud sync off.
4. Run (⌘R). Development builds never update themselves.

Without a development team, build and test from the command line with
ad-hoc signing (the exact command is in
[CONTRIBUTING.md](CONTRIBUTING.md#build-and-test)). Debug builds launched
with `-demoData` open an in-memory library of invented records instead of
yours.

**First launch.** The app seeds the fifteen built-in statuses, ten
templates (six for OPRA, four for FOIA), and a starter workspace. Set your requester identity in
**Settings → General** so generated letters fill in automatically.

## Documentation

| Document | What it covers |
| --- | --- |
| [Docs/USER-GUIDE.md](Docs/USER-GUIDE.md) | Every screen, the request lifecycle, appeals, settings, keyboard shortcuts |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Layers, engines, data model, services, and the reasons behind them |
| [Docs/ASSISTANTS.md](Docs/ASSISTANTS.md) | Connecting Claude, Codex and other AI assistants; what they can do; Activity and Undo |
| [Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md) | Adding a public-records law as a provider |
| [Docs/FOIA.md](Docs/FOIA.md) | The sourced research brief behind the federal FOIA provider |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Building, testing, the demo library, commit and schema conventions |
| [SECURITY.md](SECURITY.md) | Reporting problems; what the app protects and what it doesn't |
| [CHANGELOG.md](CHANGELOG.md) | What changed, by version |
| [Branding/BRAND.md](Branding/BRAND.md) | Icon, logo kit, palette, typography |

## Architecture

Custodian is layered, with dependencies pointing downward only: SwiftUI
features over a composition root (`AppEnvironment`, no singletons), over
services, over two pure engines (law and deadline), over a versioned
SwiftData schema. Views never mutate lifecycle state directly and never
compute deadlines; `RequestWorkflowService` is the only writer for
lifecycle transitions, and every transition appends a timeline event.
Swift 6 with default MainActor isolation; concurrency is opt-in through
actors (`AttachmentStore`, `VisionOCRProvider`, `BackupService`).

The AI, OCR, and generation features sit behind protocol seams
(`RequestIntelligenceProviding`, `OCRProviding`, `DocumentComposing`).

See [ARCHITECTURE.md](ARCHITECTURE.md) for the design document.

## Data & privacy

- Offline-first: the app contains no analytics or telemetry. Its only
  network use is the software update check (the signed update feed on
  GitHub, fetched by Sparkle's sandboxed downloader; it sends no system
  profile and nothing about your requests) and the opt-in iCloud sync
  described below, plus the federal agency directory refresh (Settings →
  Agencies), a read-only download of FOIA.gov's public agency list that
  runs only when you press Refresh. Turn automatic checks off in Settings and Custodian only
  checks when you ask. Opening an agency's web portal or composing an email
  hands off to your browser or mail app.
- Sandboxed container with the hardened runtime; file access is limited to
  what you choose.
- Data at rest is protected by the app container and FileVault, with an
  optional app lock (Touch ID / account password).
- Apple Intelligence runs on-device; nothing leaves the Mac.
- AI assistants are off by default. When you turn them on, they reach
  Custodian only through a local port on this Mac (no network listener);
  what an assistant does with what it reads is up to that assistant and
  its provider.
- iCloud sync is opt-in and off by default. Leave it off and Custodian
  stays purely local.

## Testing

Tests use Swift Testing and cover the engines, parsing, seeding,
migrations, backup and restore, the register sync, dashboard and report
metrics, search, and the workflow service against in-memory stores. Under
XCTest the app opens an empty in-memory library, never a real one.

```
xcodebuild -project Custodian.xcodeproj -scheme Custodian -destination 'platform=macOS' test
```

On a Mac where Custodian is installed and running, give the test host its
own bundle identifier so it can't collide with the running app:

```
xcodebuild -project Custodian.xcodeproj -scheme Custodian -destination 'platform=macOS' \
  PRODUCT_BUNDLE_IDENTIFIER=org.example.custodian-ci CODE_SIGN_IDENTITY=- test
```

The suite has 261 tests in 61 suites, all passing with Xcode 27 on macOS 27
(`grep -r "@Test" CustodianTests | wc -l` counts the declarations).

## Roadmap

Drawn from the design documents; none of these is scheduled.

- Additional jurisdictions (PA RTKL, NY FOIL), each one conforming
  `PublicRecordsLaw` type plus seed data.
- Multi-window support: one `AppState` per window over one shared
  environment.
- Smarter implementations behind the existing seams (OCR, document
  composition), and cloud model providers on the generic `AIProvider`
  transport.
- An inverted search index, if the corpus outgrows in-memory scanning.
- Application-level encryption at rest, if a requirement demands it
  (`PersistenceController` is the seam).

## Project layout

```
Custodian/
├── Custodian/                  App target
│   ├── App/                    CustodianApp · AppEnvironment · AppState · AppCommands
│   ├── Core/
│   │   ├── LawEngine/          PublicRecordsLaw · NewJerseyOPRA · FederalFOIA · LawRegistry
│   │   ├── DeadlineEngine/     BusinessDayCalculator · DeadlineEngine · holiday providers · FollowUpPolicy
│   │   ├── Models/             SwiftData schema (V1–V4) and @Model types
│   │   ├── Persistence/        PersistenceController · SeedService · preview data · DemoLibrary (DEBUG)
│   │   ├── Services/           Workflow · DeadlineAgenda · Attachments · SecurityScopedAccess · OCR ·
│   │   │                       Notifications · Email · Export · Import · Search · Backup · Generator ·
│   │   │                       PDF · Tripwire · AppLock · AI · Register (RecordsRegister, RegisterSyncService)
│   │   └── Utilities/          CSV · ColorHex · Formatters · MoneyInput · WebAddress
│   ├── Features/               SwiftUI views by feature (Requests, Documents, Dashboard, Search,
│   │                           Reports, ImportExport, Agencies, Contacts, Templates, Forms,
│   │                           Generator, Workspaces, Settings, Security, Root, Shared)
│   ├── Resources/              FederalAgencies.json (409 federal FOIA offices from FOIA.gov)
│   └── Assets.xcassets/        App icon, accent color
├── CustodianTests/             Swift Testing suites
├── Custodian.xcodeproj/
├── Custodian.entitlements
├── Branding/                   Icon, header, logo kit, banner, palette, BRAND.md, render scripts
├── Docs/                       USER-GUIDE · JURISDICTIONS · RELEASING · FOIA research brief ·
│                               releases/ (release notes) · Screenshots/
├── Scripts/                    release.sh · publish.sh · sparkle-key.sh · capture-screenshots.sh ·
│                               window-id.swift
├── .github/                    Issue and PR templates · Tests workflow (manual)
├── ARCHITECTURE.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── SECURITY.md
└── README.md
```

## Branding

The app icon, header, logo kit, banner, and palette live in
[Branding/](Branding/BRAND.md), all regenerable from
`Branding/Scripts/render-icon.swift` and
`Branding/Scripts/render-logo-kit.swift`. The wordmark is set in Baskerville;
the app itself uses the system font.

## Contributing

Bug reports and focused pull requests are welcome; see
[CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as
[SECURITY.md](SECURITY.md) describes.

## License

Copyright © 2026 Alexander Szeremeta.

Custodian is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free
Software Foundation, either version 3 of the License, or (at your option)
any later version. It is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; see [LICENSE](LICENSE). Custodian is a tool for
tracking requests, not legal advice; check deadlines that matter against
the statute.

Third-party notices: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

## Acknowledgements

None.
