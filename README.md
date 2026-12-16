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

Custodian is a native macOS app for filing and tracking public records
requests. It knows the federal Freedom of Information Act (FOIA) and the
public-records law of every state and the District of Columbia, starting
with New Jersey's Open Public Records Act (OPRA), where it goes deepest.
Each law is a provider in a law engine, so a new jurisdiction is an
addition, not a rewrite.

Custodian tracks each request from draft to resolution, computes the
statutory clock for the governing law, drafts the letters, files the
responses and correspondence, and shows the whole practice at a glance.

It is offline-first, sandboxed, and built on Apple frameworks: SwiftUI,
SwiftData, Swift Charts, Vision, PDFKit, UserNotifications, App Intents
and LocalAuthentication. The one third-party dependency is
[Sparkle](https://sparkle-project.org), for software updates. Custodian is
free software under the GNU General Public License, version 3 or later.

This README describes `main`. The [latest release](https://github.com/szeremeta1/Custodian/releases/latest)
can trail it; [CHANGELOG.md](CHANGELOG.md) marks what isn't released yet.

## At a glance

- **Every jurisdiction:** federal FOIA, all 50 states and the District of
  Columbia, each with its own clock, holiday calendar, extensions, appeal
  venues, exemptions, official links and draft checks
  ([the full list](#every-law-custodian-knows)).
- **Federal filing:** 409 federal FOIA offices from FOIA.gov built in, an
  opt-in Refresh from FOIA.gov, and a Filing Helper for FOIA.gov and
  agency portals.
- **Deadlines that hold up:** tolling, clock stops, corrected filing and
  received dates, interim replies, extensions and appeal windows, all
  computed by one engine.
- **Getting your history in:** a first-run Setup Assistant, and bulk
  import of spreadsheets, folders, zips and saved mail, with a dry run,
  Import History and Revert.
- **Documents:** text recognition, a review tray for imported files,
  Acrobat PDF portfolios unpacked into ordinary PDFs, and a flag on PDFs
  whose redactions left the text in the file.
- **Your own numbering:** a reference number ("R-042") on every request,
  separate from the agency's confirmation number.
- **Archive** requests without deleting them.
- **Statistics and reports:** a Statistics page, 48 ready-made reports
  and a builder for your own, exported as CSV, PDF or a printout.
- **Printing:** letters, a request's case file, a document index, fax and
  certified-mail cover sheets, agency summaries and reports print through
  one engine with your letterhead and logo, confidentiality banner,
  watermark, page numbers and Bates-style page IDs, all set in Settings →
  Printing; any filed document can be printed with page stamps.
- **AI assistants (MCP):** Claude, Codex and others can read and, if you
  allow it, record anything you can, with every change logged and
  undoable.
- **Your data stays put:** a local-only library, a safety copy of the
  database on every launch, one-file backups, and no telemetry.

## Features

### Requests and deadlines

- **Requests.** The whole lifecycle: draft, submitted, acknowledged,
  extension, response, resolution (completed, no responsive records,
  denied, withdrawn, closed), appealed and litigation, with a status
  catalog you can rename, recolor and extend, and a timeline that stays in
  date order even for requests you log after the fact.
- **Reading a reply.** Drop an agency's reply on a request and Custodian
  reads it on your Mac and suggests what it changes: acknowledged, an
  extension, a fee, exemptions cited, pages released and withheld, the
  outcome. Nothing is applied until you tick it and press Apply.
- **Deadline engine.** Every law's response clock, in business, working or
  calendar days on that jurisdiction's own holiday calendar, with
  extensions, manual overrides, overdue highlighting, countdowns and macOS
  notifications. Overdue, due this week and days late come from one
  service, so the dashboard, the list, Reports, notifications, the Dock
  badge and the menu bar item always agree.
- **Follow-ups you can work down.** Each open request has a follow-up
  date; it reminds you that morning, and **Snooze Follow-Up** (from the
  notification, the Request menu, a right-click or the menu bar) puts it
  off for a day to two weeks once you've chased. The Dock icon carries a
  badge and a menu bar item lists what is overdue, due this week and
  ready for a follow-up.
- **Stopping and correcting the clock.** **Record Tolling…** when an agency
  stops the clock on grounds its law allows (FOIA, Virginia and a few
  other states); **Stop Clock…** and
  **Restart Clock…** for any law (the days stopped move the due date out);
  **Correct Filed Date…** and **Set Received Date…** when the clock should
  run from a different day; **Record Reply…** for acknowledgements, fee
  notices and other interim replies.
- **OPRA as amended by P.L. 2024, c. 16.** The statutory extension tracks
  (14 business days for a commercial or Daniel's Law request, up to 21
  business days from the notice for records in storage), with notice that
  arrives after the original seven business days flagged as deemed-denial
  evidence. The request editor checks drafts against the 2024 specificity
  rules (correspondence and text-message requests, camera footage, the
  anonymous-request appeal tradeoff, commercial certification) before they
  go out.
- **Draft checks for every law.** Each provider lints the draft in the
  request editor: a named agency, a described record, overbreadth, date
  ranges, and the law's own rules, such as residency where only citizens
  may ask.
- **Correspondence tripwire.** Filing an `.eml` (or text recognition
  finishing on a scanned letter) scans incoming mail for "still
  interested" checks, demands to narrow the request and threats of
  administrative closure. A hit logs a flagged timeline event, notifies
  you, and a seeded Still-Interested Response template answers it.
- **Exemption ledger.** Record each exemption an agency cites (catalogs
  for every law, plus free-form entries); claims link to the appeal that
  challenges them and settle when the decision is recorded. The dashboard
  shows how often each exemption is cited and how often you beat it.
- **Appeals.** Every law's appeal venues with their filing windows: for
  OPRA, the Government Records Council and the Superior Court (both 45
  days); for FOIA, the agency appeal, OGIS mediation and district court.
  Draft the GRC complaint or FOIA appeal from a template, mark it filed
  with its docket number, record the decision, and go on to the next venue
  without losing the first.
- **Reference numbers.** Give each request your own number ("R-042"),
  separate from the agency's confirmation number. It shows as a chip in
  the list and on the tracking card, sorts naturally (Sort → Reference
  No.), is searchable and unique, and new requests take the next number
  once your library uses them.
- **Archive.** Hide a request without deleting it (⌃⌘A). It leaves every
  list, figure, chart, report and reminder, and comes back unchanged.
- **Official links.** The request inspector links each law's statute,
  portals, forms, guidance and appeal bodies.

### Law engine

Everything jurisdiction-specific (deadlines, holiday calendars,
terminology, extension tracks, tolling, appeal venues, exemption catalogs,
practice notes, official links and draft checks) lives in
`PublicRecordsLaw` providers. Requests under different laws live side by
side, per workspace, agency or request, each with the right clock, and
every governing-law picker lists them all.

#### Every law Custodian knows

Federal FOIA, all 50 states and the District of Columbia. A law with two
clocks is listed twice in the app (Alaska, Idaho, Minnesota and Montana).
Where a law sets no fixed deadline, Custodian says so rather than invent
one. Each state's rules are traced to the statute and official guidance in
its research brief in [Docs/Jurisdictions](Docs/Jurisdictions), with
anything not confirmed from a primary source marked unverified; provider
names and ids are in [Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md).

| Jurisdiction | Law | Response clock |
| --- | --- | --- |
| Federal | FOIA | 20 working days |
| Alabama | Open Records Law | 10 calendar days to acknowledge |
| Alaska | Public Records Act | 10 working days (executive agencies); none (others) |
| Arizona | Public Records Law | No fixed deadline ("promptly") |
| Arkansas | FOIA | 3 working days |
| California | CPRA | 10 calendar days |
| Colorado | CORA | 3 working days |
| Connecticut | FOIA | 4 business days |
| Delaware | FOIA | 15 business days |
| District of Columbia | D.C. FOIA | 15 business days |
| Florida | Public Records Act | No fixed deadline ("promptly") |
| Georgia | Open Records Act | 3 business days |
| Hawaii | UIPA | 10 business days |
| Idaho | Public Records Act | 3 working days (residents); 21 days (nonresidents) |
| Illinois | FOIA | 5 business days |
| Indiana | APRA | 7 calendar days |
| Iowa | Open Records Law | No fixed deadline |
| Kansas | KORA | 3 business days |
| Kentucky | Open Records Act | 5 business days |
| Louisiana | Public Records Law | 3 business days (records in use) |
| Maine | FOAA | 5 business days to acknowledge |
| Maryland | PIA | 30 calendar days |
| Massachusetts | Public Records Law | 10 business days |
| Michigan | FOIA | 5 business days |
| Minnesota | Data Practices Act | None (public data); 10 business days (data about you) |
| Mississippi | Public Records Act | 7 working days |
| Missouri | Sunshine Law | 3 business days |
| Montana | Right to Know | 5 business days to acknowledge (state); none (local) |
| Nebraska | Public Records Statutes | 4 business days |
| Nevada | NPRA | 5 business days |
| New Hampshire | Right-to-Know Law | 5 business days |
| New Jersey | OPRA | 7 business days |
| New Mexico | IPRA | 15 calendar days |
| New York | FOIL | 5 business days |
| North Carolina | Public Records Law | No fixed deadline ("as promptly as possible") |
| North Dakota | Open Records Law | No fixed deadline ("reasonable time") |
| Ohio | Public Records Act | No fixed deadline ("reasonable period") |
| Oklahoma | Open Records Act | No fixed deadline ("prompt, reasonable access") |
| Oregon | Public Records Law | 5 business days to acknowledge |
| Pennsylvania | RTKL | 5 business days |
| Rhode Island | APRA | 10 business days |
| South Carolina | FOIA | 10 business days |
| South Dakota | Open Records Law | 10 business days |
| Tennessee | Public Records Act | 7 business days |
| Texas | Public Information Act | 10 business days (outer limit) |
| Utah | GRAMA | 10 business days |
| Vermont | Public Records Act | 3 business days |
| Virginia | FOIA | 5 working days |
| Washington | PRA | 5 business days |
| West Virginia | FOIA | 5 business days |
| Wisconsin | Public Records Law | No fixed deadline ("as soon as practicable") |
| Wyoming | Public Records Act | 30 calendar days |

#### Where it goes deepest: OPRA and FOIA

| | NJ OPRA | Federal FOIA |
| --- | --- | --- |
| Response clock | 7 business days, NJ State holiday calendar | 20 working days, federal holiday calendar |
| Extension | 14 business days (commercial, Daniel's Law); up to 21 business days from the notice (records in storage) | 10 working days for unusual circumstances; tolling for a request for information or a fee question |
| Appeal venues | Government Records Council and Superior Court, each 45 days | Agency appeal (Custodian counts 90 calendar days from the letter, and shows the agency's own rule when the directory has it); OGIS mediation; district court |
| Exemption catalog | OPRA's categories, including those added in 2024 | (b)(1)–(b)(9) |
| Letters | Request, certifications, follow-up, GRC complaint, Special Service Charge challenge | Request, administrative appeal, fee waiver, Still-Interested response |

- **Federal FOIA.** Fee categories with statutory letter language,
  expedited processing with a certified justification, a Referred to
  Another Agency status, fee limits when an agency misses its deadline,
  and appeal notes that say where the law is unsettled. Research brief:
  [Docs/FOIA.md](Docs/FOIA.md).
- **Federal agency directory.** 409 federal FOIA offices from FOIA.gov's
  agency list, bundled with the app and added only through **Add Federal
  Agencies…**: intake email and address, portal or FOIA.gov request form,
  public liaison, median processing days and, for 319 of them, the
  agency's own appeal window and office. Portal-only intake is flagged. An
  opt-in **Refresh from FOIA.gov** in Settings → Agencies updates it.
  Picking a federal agency makes the request a FOIA request.
- **Agency track record.** Each agency's page shows how it has treated
  your requests: median days to a first answer, deadlines kept, denial
  rate, typical fee and the exemptions it cites most, each with the
  number of requests behind it. The same line appears when you pick the
  agency on a new request.
- **Filing Helper.** Each answer FOIA.gov and agency portals ask for, with
  its own Copy button, and buttons that open the agency's FOIA.gov form,
  its portal or a new email. Nothing is submitted for you.

### Letters

- **Letters.** One section for templates and the letters they write:
  pick a template and see the finished letter with a live preview, PDF
  export, email hand-off and filing back onto the request, or switch to
  the template's wording to edit it.
  Thirteen built-in templates. Ten are written for one law: the OPRA request, the commercial-use and
  criminal-conviction certifications, an OPRA follow-up, the GRC
  complaint, a Special Service Charge challenge, and the FOIA request,
  administrative appeal, fee-waiver request (walking DOJ's six factors)
  and Still-Interested response. Three more work under every law,
  the 50 states and D.C. included: a request letter, a follow-up and an
  appeal of a denial. Each takes the statute's name and citation, the
  official's title and the response period from the request's law, so
  a Pennsylvania request cites the Right-to-Know Law and its five
  business days and an Ohio one claims no deadline the law doesn't set.
  Write your own, with `{{TOKEN}}` placeholders, for one law or all.
- **Email.** Compose through Apple Mail, Outlook or your default mail
  app; file correspondence by dragging `.eml` messages onto a request.

### Documents

- **Documents.** Every document obtained through your requests, with
  Quick Look thumbnails, workspace and kind filters, space-bar preview and
  a review tray (Needs Review, Inbox, Imported Today) for imported files.
- **Attachments.** Copied in or linked where they are, with drag and drop
  and text extraction (PDF text layers, Vision for scans) feeding search.
- **Acrobat PDF portfolios.** A PDF that only says "open this portfolio in
  Acrobat" is unpacked into one ordinary PDF of the documents inside, with
  a bookmark for each; the original is kept beside it.

- **Failed redactions flagged.** Every PDF is checked as it arrives for
  boxes, white-out, highlights and unapplied redaction marks that cover
  text still in the file. Custodian says which pages; it never shows the
  covered text and never changes the file.

### Getting started and importing

- **Setup Assistant.** Seven short, skippable steps on a new library, or
  **Explore with Sample Data** to try Custodian on invented requests that
  you remove in one click.
- **Import** (File → Import…, ⇧⌘I, a drop on the window or Dock icon,
  Open With, or the Shortcuts action **Import into Custodian**).
  Spreadsheets (CSV, TSV, Excel, JSON, pasted tables) with recognised
  columns, translated status wording, agencies matched across spellings
  and a dry run before anything is written. Files, folders, zip archives
  and saved mail, each filed on the request it belongs to with the reason
  shown. Importing the same thing twice makes no duplicates, and **File →
  Import History** reverts any import.
- **Export.** File → Export Requests… (⇧⌘E) writes CSV or JSON, for
  everything or one workspace, and reads back in.

### Dashboard, reports and workspaces

- **Dashboard.** Today's work: Up Next, what is overdue, due this week
  and due for a follow-up, documents waiting for review, fees to pay and
  what just closed. Trends live in Statistics.
- **Statistics.** A page of headline figures (open, overdue, due this
  week, deadlines kept, median days to first response and to
  completion, records released, appeals won, fees paid) and charts:
  filed and resolved by month, backlog, outcomes, deadlines kept overall
  and by law, response times, overdue aging, an agency scorecard, fees
  by month, exemptions claimed and how requests were sent. Filter by
  workspace, law and period; click any figure to open the report behind
  it.
- **48 ready-made reports** in eight groups: Overview, Deadlines &
  Compliance, Agencies, Outcomes, Fees, Appeals & Exemptions, Activity &
  Workload, and Chronologies & Evidence. Among them: overdue aging,
  deadline compliance by agency and by law, agency scorecards and
  response times, release rates, fee ledgers, appeal outcomes, exemption
  frequency, and dated chronologies ready for a complaint or an appeal.
  Every report says in its notes exactly how its figures are counted.
- **A report builder.** Start from any report or from scratch: a list of
  requests, a summary grouped by any of 20 dimensions (agency, law,
  status, outcome, month, county, tag, exemption, appeal venue and more)
  with any of 43 figures (counts, release and denial rates, on-time
  rate, median and average days, fees, appeal win rate and more), or a
  chronology. Filter by period, workspace, law, agency, status, outcome
  and tag, sort, keep the top 5 to 100, and chart it as bars, columns, a
  line or a donut. Save it under **My Reports**; export as CSV, CSV for
  Excel or PDF, or print.
- **Workspaces.** Group requests by matter (an incident, a lawsuit, a
  town), each with its own default law; drag requests between them.
- **Filters and smart lists.** Narrow the request list by status,
  agency, law, tag, county, municipality, date filed, fees and records
  received, together, and save any combination as a smart list in the
  sidebar that always shows what matches now.

### Mac conventions

- One window in three columns with an inspector, menu commands for every
  request action, ⌘1–⌘6 for the sidebar, ⌘K to search everything,
  right-click menus, multi-select, drag and drop, Undo and Redo, Quick
  Look on Space, and state restored on relaunch. Every shortcut is listed
  in the [user guide](Docs/USER-GUIDE.md#keyboard-shortcuts).
- **Apple Intelligence**, on Macs that have it: autofill a request from a
  plain-English description, draft follow-ups, refine letters and suggest
  import columns. On-device, free and private; hidden elsewhere. Every AI
  control carries the `sparkles` symbol.

### AI assistants (MCP)

Claude, Codex and any other assistant that speaks the Model Context
Protocol can read your requests, deadlines, agencies and documents and,
if you allow it, do what you can do in the app: record responses, fees,
replies and extensions, file documents (up to 200 MB each), start
appeals, import, keep agencies and templates, read the Statistics page,
and run, save and remove reports. Off by default, read
only until you choose otherwise, optionally limited to chosen workspaces
or to changes you approve one by one. **Window → Assistant Activity**
logs every call with Undo. Assistants never send, file, pay or delete a
request or workspace. See [Docs/ASSISTANTS.md](Docs/ASSISTANTS.md), and
[Docs/MCP-PARITY.md](Docs/MCP-PARITY.md) for the action-by-action list.

### Backup and security

- **Backup and restore.** Settings → Backup → **Back Up Now…**
  saves the whole library (database, attachments, settings) as one zip;
  **Restore from Backup…** stages it, applies it on the next launch
  before the library opens, and keeps the replaced data in a
  `PreRestore` folder. Turn on **Encrypt backups with a passphrase** and
  the file is AES-256-GCM encrypted before it leaves the app.
- **Local only.** The library stays on this Mac and never syncs through
  iCloud (iCloud sync was removed in 1.3.2 after CloudKit's "account
  changed" reset emptied a real library at launch). Each launch keeps a
  safety copy of the database, the newest seven, in `Safety Copies`
  beside the store. A library that won't open is copied aside and offered
  for restore, never replaced with an empty one.
- **App lock.** Touch ID or your account password, on top of the sandbox
  and FileVault. Locks at launch, when the Mac sleeps or its screen
  locks, and after an idle period you choose.
- **Fingerprints and Verify Integrity.** Every document and saved email
  gets a SHA-256 fingerprint as it is filed. Request → **Verify
  Integrity…** (or File → **Verify Library Integrity…**) hashes them
  again and says which changed or went missing.
- **Tamper-evident timeline.** Each timeline entry is sealed with a hash
  of itself and the seal before it. Verify Integrity names an entry that
  was changed outside Custodian and counts any that were removed.
- **Evidence packages.** Request → **Export Evidence Package…** writes
  one request's files, record and sealed timeline as a zip with a
  manifest and a `SHA256SUMS` anyone can check without Custodian,
  optionally encrypted.
- **Appeal packets.** Request → **Export Appeal Packet…** assembles the
  record a GRC complaint, FOIA appeal or court complaint attaches as one
  PDF: summary in the venue's own words, the request, the chronology,
  the exemption ledger, an exhibit index with page numbers, and every
  exhibit behind a cover page, with bookmarks and fingerprints.
- **Copies without metadata.** Right-click a document → **Save a Copy
  Without Metadata…** for a PDF or image with the author, software, GPS
  and device details stripped, before you send it to anyone.

## Screenshots

Captured from the built-in demo library: every agency, person and record
shown is invented. Images follow your GitHub theme (light or dark).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/dashboard-dark.png">
  <img alt="Dashboard: Up Next deadlines, stat cards and the lists of what needs attention today" src="Docs/Screenshots/dashboard.png">
</picture>

<table>
  <tr>
    <td width="50%">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/requests-dark.png">
  <img alt="All Requests with deadline and follow-up badges, and a request's tracking card" src="Docs/Screenshots/requests.png">
</picture>

**All Requests** — deadline and follow-up badges; filter, sort, save
smart lists and group by workspace.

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
    <td width="50%">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Screenshots/import-review-dark.png">
  <img alt="The import review: what a spreadsheet will add, update or skip before anything is written" src="Docs/Screenshots/import-review.png">
</picture>

**Import** — a dry run of every row before anything is written.

</td>
  </tr>
</table>

To regenerate them, run `Scripts/capture-screenshots.sh` (see
[CONTRIBUTING.md](CONTRIBUTING.md#the-demo-library)).

## Requirements

- macOS 15 or later (deployment target 15.0)
- Apple Intelligence features need a Mac and macOS version that support the
  FoundationModels framework (macOS 26 or later); they are hidden elsewhere
- Xcode 27 to build (Swift 6 language mode, default MainActor isolation)

## Install

**Download.** Get the notarized DMG from
[Releases](https://github.com/szeremeta1/Custodian/releases/latest) and open
it: the installer window shows Custodian beside your Applications folder,
with an arrow; drag one onto the other.

**Updates.** Custodian updates itself through Sparkle. **Settings → General →
Software Update** chooses between checking automatically (daily) and
checking only when you choose **Custodian → Check for Updates…**, and
whether a found update installs on its own. Every update is signed twice,
with the project's Developer ID (and notarized by Apple) and with its
EdDSA update key, and the update feed itself is signed, so a tampered
download or feed is refused.

**Build from source.**

1. Clone the repository and open `Custodian.xcodeproj` in Xcode 27.
2. Select the `Custodian` scheme and a "My Mac" destination.
3. In Signing & Capabilities, choose your own team (the project names the
   maintainer's). The App Group is team-prefixed, so it follows your team.
   The app has no iCloud or push capability, so no provisioning profile is
   needed.
4. Run (⌘R). Development builds never update themselves.

Without a development team, build and test from the command line with
ad-hoc signing (the exact command is in
[CONTRIBUTING.md](CONTRIBUTING.md#build-and-test)). Debug builds launched
with `-demoData` open an in-memory library of invented records instead of
yours.

**First launch.** On an empty library the Setup Assistant opens: your name
and address for letters, the law you usually file under, storage,
workspaces, bringing in what you have, and reminders. Custodian also seeds
the fifteen built-in statuses, the thirteen built-in templates and a starter
workspace.

## Documentation

| Document | What it covers |
| --- | --- |
| [Docs/USER-GUIDE.md](Docs/USER-GUIDE.md) | Every screen, the request lifecycle, appeals, import, settings, keyboard shortcuts |
| [Docs/ASSISTANTS.md](Docs/ASSISTANTS.md) | Connecting Claude, Codex and other AI assistants; what they can do; Activity and Undo |
| [Docs/MCP-PARITY.md](Docs/MCP-PARITY.md) | Every app action and the assistant tool that does the same (generated) |
| [Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md) | Every law Custodian ships, and how to add one |
| [Docs/Jurisdictions/](Docs/Jurisdictions) | The sourced research brief behind each state's provider |
| [Docs/FOIA.md](Docs/FOIA.md) | The sourced research brief behind the federal FOIA provider |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Layers, engines, data model, services, and the reasons behind them |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Building, testing, the demo library, commit and schema conventions |
| [Docs/RELEASING.md](Docs/RELEASING.md) | How a release is built, signed, notarized and published |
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
Every import goes through one `ImportEngine`, and AI assistants reach the
app through a small helper and a local port, never the store. Swift 6
with default MainActor isolation; concurrency is opt-in through actors.

See [ARCHITECTURE.md](ARCHITECTURE.md) for the design document.

## Data and privacy

- **Offline-first.** No analytics, telemetry or crash reporting. Custodian
  goes online for two things only:
  - **Software updates.** Sparkle's sandboxed downloader fetches the
    signed update feed from GitHub, daily if automatic checks are on in
    Settings → General, otherwise only when you choose Check for Updates….
    It sends no system profile and nothing about your requests.
  - **Refresh from FOIA.gov** (Settings → Agencies), a read-only download
    of FOIA.gov's public agency list that runs only when you press it and
    sends nothing but an API key.
- Opening an agency's web portal or composing an email hands off to your
  browser or mail app.
- **Sandboxed** with the hardened runtime; file access is limited to what
  you choose.
- Your library stays on this Mac, in the app's containers, protected by
  FileVault and the optional app lock. It never syncs through iCloud.
- Apple Intelligence runs on-device; nothing leaves the Mac.
- AI assistants are off by default. When you turn them on, they reach
  Custodian only through a local port on this Mac (no network listener);
  what an assistant does with what it reads is up to that assistant and
  its provider.

## Testing

Tests use Swift Testing and cover the deadline and law engines (every
provider's clock, calendar, tiers and draft checks), parsing, import and
export, seeding, on-disk migrations, backup and restore, dashboard and
report metrics, search, the workflow service, PDF portfolios, the federal
directory, and every assistant tool and gate, against in-memory stores.
Under XCTest the app opens an empty in-memory library, never a real one.

```
xcodebuild -project Custodian.xcodeproj -scheme Custodian -destination 'platform=macOS' test
```

On a Mac where Custodian is installed and running, give the test host its
own bundle identifier so it can't collide with the running app:

```
xcodebuild -project Custodian.xcodeproj -scheme Custodian -destination 'platform=macOS' \
  PRODUCT_BUNDLE_IDENTIFIER=org.example.custodian-ci CODE_SIGN_IDENTITY=- test
```

On 2026-11-30 the suite had 699 `@Test` declarations (more cases, since
some are parameterized); `grep -r "@Test" CustodianTests | wc -l` counts
them. It must stay green with Xcode 27 on every commit to `main`.

## Roadmap

Ideas, none of them scheduled.

- Outlook `.msg` import, and a Share extension for Finder and Mail.
- Multi-window support: one `AppState` per window over one shared
  environment.
- An inverted search index, if libraries outgrow in-memory scanning.
- Application-level encryption at rest, if a requirement demands it
  (`PersistenceController` is the seam).

## Project layout

```
Custodian/
├── Custodian/                  App target
│   ├── App/                    CustodianApp · AppEnvironment · AppState · AppCommands ·
│   │                           SidebarDestinations · NavigationRestoration · ImportIntent
│   ├── Core/
│   │   ├── LawEngine/          PublicRecordsLaw · LawRegistry · NewJerseyOPRA · FederalFOIA ·
│   │   │                       Northeast/ · States/ (the South) · Midwest/ · West/
│   │   ├── DeadlineEngine/     BusinessDayCalculator · DeadlineEngine · tolling · holiday
│   │   │                       providers · Northeast/ · Midwest/ · West/ · FollowUpPolicy
│   │   ├── Models/             SwiftData schema (V1–V11) and @Model types
│   │   ├── Persistence/        PersistenceController · SeedService · DemoLibrary (DEBUG)
│   │   ├── Services/           Workflow · DeadlineAgenda · DeadlineGlance · Attachments · OCR · PDF portfolios ·
│   │   │                       Notifications · Email · Export · Search · Request filters ·
│   │   │                       Backup · Generator ·
│   │   │                       Federal directory · Filing Helper · Updates · AI ·
│   │   │                       Import/ (ImportEngine) · Assistants/ (MCP)
│   │   └── Utilities/          CSV · ChoiceSearch · ColorHex · Formatters · MoneyInput · WebAddress
│   ├── Features/               SwiftUI views by feature (Root, Requests, Documents, Dashboard,
│   │                           Reports, Import, ImportExport, Setup, Assistants,
│   │                           Agencies, Letters, Workspaces,
│   │                           Settings, Security, MenuBar, Shared)
│   ├── Resources/              FederalAgencies.json (409 federal FOIA offices from FOIA.gov)
│   └── Assets.xcassets/        App icon, accent color
├── CustodianAssistantBridge/   custodian-mcp, the helper assistants start
├── Shared/                     The wire format shared by the app and the helper
├── CustodianTests/             Swift Testing suites
├── Custodian.xcodeproj/
├── Branding/                   Icon, header, logo kit, banner, palette, BRAND.md, render scripts
├── Docs/                       USER-GUIDE · ASSISTANTS · MCP-PARITY · JURISDICTIONS ·
│                               Jurisdictions/ · FOIA · RELEASING · releases/ · Screenshots/
├── Scripts/                    release.sh · make-dmg.sh · publish.sh · sparkle-key.sh ·
│                               capture-screenshots.sh · mcp-parity-doc.py · federal-directory/
├── .github/                    Issue and PR templates · Tests workflow (manual)
├── ARCHITECTURE.md · CHANGELOG.md · CONTRIBUTING.md · SECURITY.md
└── LICENSE · THIRD-PARTY-NOTICES.md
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
