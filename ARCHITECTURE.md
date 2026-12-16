# Custodian — Architecture

This document explains how Custodian is put together and, more importantly,
why: so that new jurisdictions, smarter providers behind the existing
seams, and new export formats land as additions, not rewrites. It
describes `main` (schema V11). For using the app, see
[Docs/USER-GUIDE.md](Docs/USER-GUIDE.md); for adding a law, see
[Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md).

## Layering

```
┌────────────────────────────────────────────────────────────┐
│ Features/            SwiftUI views + screen-level models   │
│   Root · Requests · Documents · Attachments · Dashboard ·  │
│   Reports · Agencies · Letters · Import · ImportExport ·   │
│   Setup ·                                                  │
│   Assistants · Workspaces · Settings · Security · Shared   │
├────────────────────────────────────────────────────────────┤
│ App/                 Composition root & window state       │
│   CustodianApp · AppEnvironment · AppState · AppCommands · │
│   SidebarDestinations · NavigationRestoration · ImportIntent│
│   NotificationResponder · GlanceCoordinator                │
├────────────────────────────────────────────────────────────┤
│ Core/Services/       Behavior                              │
│   RequestWorkflowService · DeadlineAgendaService ·         │
│   DeadlineGlance · NotificationPlan · RequestFilterService │
│   AttachmentStore · PortfolioUnpacker · OCR ·              │
│   RedactionScanner · RedactionCheckService ·               │
│   Intake/ (ReplyReader, ResponseIntakeService) ·           │
│   Notifications · Email/EML · CorrespondenceTripwire ·     │
│   Generator/Templates · PDFRenderer · Export ·             │
│   AppealPacket (contents, renderer, service) ·             │
│   Print/ (profile, paginator, stamper, engine, builders) · │
│   Import/ (ImportEngine) · Search · Backup · AppSettings · │
│   AppLock · AI · FederalDirectoryStore · Filing Helper ·   │
│   UpdateService · Assistants/ (AssistantHub, MCPServer)    │
├────────────────────────────────────────────────────────────┤
│ Core/LawEngine/      Jurisdiction knowledge (providers)    │
│ Core/DeadlineEngine/ Business-day & holiday arithmetic     │
├────────────────────────────────────────────────────────────┤
│ Core/Models/         SwiftData schema (versioned)          │
│ Core/Persistence/    Container setup · seeding · fixtures  │
└────────────────────────────────────────────────────────────┘
```

Dependencies point downward only. Views never mutate lifecycle state
directly and never compute deadlines; they call services. Engines are pure
value types with no SwiftData or SwiftUI imports.

## Dependency injection

`AppEnvironment` is the composition root: every service is constructed once
in its initializer and injected into the view tree with `.environment(_:)`.
There are no singletons. `AppEnvironment.preview()` builds the identical
graph against an in-memory store, an ephemeral attachment directory, and a
scratch `UserDefaults` — previews and tests run the real wiring.

`AppEnvironment.testHost()` is the same graph with an empty in-memory
library and one reused scratch defaults suite: when the process is only the
host for the test bundle, `CustodianApp` builds it instead of `live()`, so
a test run can never open or migrate a real store.

`AppState` (window navigation, selections, presented sheets) is deliberately
separate from `AppEnvironment` (services). The app has a single main
window (a SwiftUI `Window` scene, like Music and Photos), because one
`AppState` serves one window; multi-window support would mean one
`AppState` per window over one shared environment.

## Concurrency model

Swift 6 language mode with **default MainActor isolation** and
approachable concurrency (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`,
`SWIFT_APPROACHABLE_CONCURRENCY = YES`; the project builds with Xcode 27),
plus member import visibility, so a file sees only the modules it imports:

- Models, views, view models, and most services are MainActor — correct for
  a document-style app and eliminates data-race risk by default.
- Truly concurrent work is opt-in via actors: `AttachmentStore` (file
  copies), `VisionOCRProvider` (recognition) and `BackupService` (archive
  and restore). Data crosses actor boundaries only as `Sendable` value
  types (`StoredFile`, `ParsedEmail`).
- Engines and parsers are `nonisolated` value types, callable from anywhere
  and unit-testable without an event loop.

## The two engines

### Law engine (`Core/LawEngine`)

`PublicRecordsLaw` is the provider contract: identifier, citation,
jurisdiction, terminology, response period, holiday provider, submission
methods, form descriptors, appeal venues and guidance, practice notes, and
`validate(_:)` over a plain `RequestDraft` value. Providers also publish
`extensionTiers` (each with a length, an anchor such as receipt or the
custodian's notice, and whether notice must come inside the original
window), `tollingRules` (the grounds on which the clock may stop),
an `exemptionCatalog`, and `officialResources` (`LawResource`: https-only
links to the statute, portals, forms, guidance and appeal bodies, shown
as the inspector's Official links). Those are the vocabularies behind the
extension and tolling sheets, the exemption ledger and the inspector.
`appealPacketProfile(for:)` words the record that goes with an appeal
to one of the law's venues (the filing's name, the two sides, the
provision): NJ and FOIA answer for their own venues, and every other
provider gets wording from its terminology.

`LawRegistry.standard()` is the single registration point. It holds 58
providers: `NewJerseyOPRA`; `FederalFOIA` (built from the sourced brief in
`Docs/FOIA.md`); and every state and the District of Columbia, grouped by
region in `LawEngine/Northeast/`, `LawEngine/States/` (the South),
`LawEngine/Midwest/` and `LawEngine/West/`, each with a sourced brief in
`Docs/Jurisdictions/<ST>.md`. A law with two clocks is registered twice
(Alaska executive and other agencies, Idaho residents and nonresidents,
Minnesota public data and data about you, Montana state and local).
`ResponsePeriod` is `.businessDays`, `.calendarDays` or
`.noFixedDeadline`; for the last, `responseDueDate` returns nil and no
deadline, reminder or overdue count is invented. Draft checks shared by
most laws live in `CommonRequestChecks` and the regional helpers
(`NortheastLawChecks`, `MidwestLawChecks`, `WesternLawChecks`);
`NewJerseyOPRA.validate` carries the P.L. 2024, c. 16 rules
(correspondence and footage specificity, the anonymous-appeal tradeoff).

Requests, workspaces and templates persist a `lawID` string; agencies
carry an optional `defaultLawID`, so picking a federal agency flips the
request to FOIA automatically. Persisted ids (law, tier, venue,
exemption) never change: a tier that turns out to be misnamed is renamed,
not re-identified, and stored dates don't move. Adding a law is one
conforming type, a holiday calendar and a registry line; see
[Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md).

### Deadline engine (`Core/DeadlineEngine`)

`BusinessDayCalculator` is the only place in the app that counts days. It
composes a `Calendar` with a `HolidayProvider`. `NewJerseyHolidayProvider`
encodes the days State offices close under N.J.S.A. 36:1-1 and N.J.A.C.
4A:6-2.4(c): fixed holidays with Sat→Fri / Sun→Mon observation (handling
year-boundary shifts like New Year's 2022 → observed Dec 31, 2021),
floating holidays, Good Friday via the Gregorian Easter algorithm,
Election Day and the third-Friday-in-June Juneteenth, but not Lincoln's
Birthday, when State offices stay open. It also counts the Friday after
Thanksgiving as closed: the State works that day, but New Jersey's
counties and towns don't, and most OPRA requests go to them, so a State
agency's date comes out a business day late in that week and never a day
early. `FederalHolidayProvider` is the OPM calendar plus the days an
executive order closed the executive branch (December 24 and 26, 2025).
`UnitedKingdomHolidayProvider` is every bank holiday in any part of the
United Kingdom (Freedom of Information Act 2000, s. 10(6)).
`PublishedHolidayTables` holds what the governments published for 2025
through 2028, with sources; the New Jersey, federal and UK calendars are
tested against it year by year. The state calendars are `RuleBasedHolidayProvider` rule
tables (in `DeadlineEngine/Northeast/`, `Midwest/` and `West/`, and as
`holidays` on each Southern provider); each `regionName` must be unique,
because the business-day cache is keyed by it.

Four rules hold for every law, and `DeadlineCorrectnessTests` pins each:

1. **Day zero is the day of receipt.** A request that arrives on a
   weekend, a holiday or a day the office is closed is received on the
   next business day (`BusinessDayCalculator.dayZero(forReceiptOn:)`),
   and a period in business days is counted from there.
2. **An agency's own closed days are data.** `Agency.closedDays` lists
   days its offices are shut beyond the law's calendar, one
   `YYYY-MM-DD` per line. `AgencyClosures` parses it and
   `AgencyHolidayProvider` adds it to the law's calendar, so the days
   are skipped for that agency's requests only. Changing the list
   recounts the agency's open requests
   (`RequestWorkflowService.recomputeDeadlines(for:)`).
3. **Due by the end of the day.** On the due date the assessment is
   `dueToday`, never overdue; `DeadlineEngine.earliestChaseDate(for:)`
   is the business day after it, which is also the computed follow-up
   date.
4. **One due date.** `RecordsRequest.effectiveDueDate` is the manual
   override when there is one; otherwise the extended (or statutory)
   date, or a later date the agency itself gave (`agencyStatedDueAt`).
   An agency's earlier date never shortens the deadline.
   `dueDateBasis` says which of them it is.

A request under no law Custodian knows has the law id `other`
(`LawRegistry.otherLawID`): no due date is computed, business days are
plain weekdays, and the follow-up date counts from the last contact.

`DeadlineTolling` re-runs the business days left when a clock stopped
from the day it restarts (FOIA tolling and the state tolling rules).
Clock stops for any law are `ClockPause` rows on the request: while one
is open no deadline runs, and when it ends the business days it covered
push the due dates out. A request's `agencyReceivedAt`, when set, starts
the clock instead of the filing date. `FOIAFeeDeadline` decides which
deadline governed and when the agency first answered, so the fees section
can say which fees a late agency may no longer charge
(`FOIAFeeLimitation`).

`DeadlineEngine` turns dates into `DeadlineAssessment` values (pending /
due-today / overdue with business-day counts and urgency) that the UI
renders directly. Deadline precedence is override, then the later of
the extension (or statutory date) and the agency's own date, implemented
once on the model (`effectiveDueDate`). Holiday lists are
computed once per year and cached, not per day counted.

`DeadlineAgendaService` is the single source of truth for "what is due and
what is late": the dashboard tiles, Up Next, Needs Attention, and the
request list's Overdue and Due This Week filters all read one agenda, so
their counts can never disagree. It covers both response deadlines and
appeal filing windows, and delegates all day counting to the engine.

## Appeal packet

Request → Export Appeal Packet… writes the record an appeal attaches as
one PDF, in three layers. `AppealPacket` (pure values) decides what the
packet says: summary, request, chronology, exemption and release
ledgers, exhibit index, in that order, from an `AppealPacketInput` and
the law provider's `AppealPacketProfile`. `AppealPacketRenderer`
(nonisolated; CoreText and PDFKit) typesets that front on US Letter
pages, copies each PDF exhibit's own pages in untouched behind a cover
page, sets emails and text files on pages, and lays the front out until
the page numbers the index prints agree with where the exhibits land.
`AppealPacketService` (MainActor) gathers the input from a request,
runs the renderer off the main thread and notes the export on the
timeline with the PDF's SHA-256. It reuses the evidence package's
pieces: `IntegrityService` to find each file, `FileHasher` and the
`verified / changed / unrecorded / missing` statuses for the exhibit
fingerprints, and the timeline seal summary. The chronology leaves out
the same bookkeeping entries the reports do
(`ReportingService.bookkeepingKinds`).

## Data model

Twenty `@Model` types under a versioned schema. `CustodianSchemaV1`
through `CustodianSchemaV10` are frozen snapshots (nested model classes
that exist only for the migration plan); `CustodianSchemaV11` lists the
live classes, and `CustodianMigrationPlan` carries lightweight V1 → V2
(six additive FOIA fields), V2 → V3 (the `ExemptionClaim` model plus
`RecordsRequest.extensionTierID` / `.extensionNoticeOn`), V3 → V4
(fifteen additive records-register fields on `RecordsRequest`), V4 → V5
(`RecordsRequest.archivedAt`), V5 → V6 (the `ImportBatch` model, and
defaulted provenance, dedupe and threading attributes such as
`importBatchID`, `Attachment.sha256` and `EmailMessage.messageID`) and
V6 → V7 (the `ClockPause` model and
`RecordsRequest.agencyReceivedAt`) and V7 → V8 stages (the timeline
seal: five attributes on `TimelineEvent`, two on `RecordsRequest`), and
one custom stage, V8 → V9, described below, then lightweight V9 → V10
(the `RequestBatch` model and `RecordsRequest.batch`) and V10 → V11
(one defaulted attribute, `Agency.closedDays`) stages. Real
on-disk migration tests (`MigrationTests`) write data under the frozen
snapshots and reopen them under the plan, and one test holds the newest
frozen snapshot to the live models minus the newest stage's fields.

**Sealed timeline.** `TimelineSeal` (Core/Persistence, pure) is the
arithmetic: a seal is SHA-256 over an entry's content, its number on its
request and the seal before it. `TimelineSealer.sealPending` runs inside
both save paths (`saveForUndo`, `saveWithoutUndo`), so an entry is sealed
in the save, and the Undo step, that writes it; launch seals anything
older. Only the sealer writes the seal fields. Code that changes a sealed
entry on purpose calls `TimelineSealer.markChanged`, which gives the
entry a new number and remembers the old one. `IntegrityService.verify`
reports altered and removed entries next to changed files.
Design rules:

- **Local only, no CloudKit.** `PersistenceController` always opens the
  store with `cloudKitDatabase: .none` at the URL `LibraryLocation` gives.
  CloudKit mirroring deletes every local row when it decides the iCloud
  identity changed (it did, on 2026-11-30); iCloud sync was removed for
  that. To-one relationships stay optional and attributes defaulted.
- **Denormalized venue**: requests copy custodian/municipality/county from
  the agency at assignment; later agency edits never rewrite history.
- **Stable string keys** for statuses (`statusKey`) and laws (`lawID`)
  rather than enums in the store — both catalogs are user-extensible.
- **Store-independent identity**: requests carry a `uid: UUID` used for
  notification identifiers and export round-trips.
- Cascade rules: workspace → requests → (events, notes, fees, attachments,
  emails); agencies/tags nullify.

`RequestWorkflowService` is the only writer for lifecycle transitions.
Every transition appends a `TimelineEvent`, stamps milestone dates,
recomputes deadlines through the engine, saves, and reschedules
notifications — so the timeline is an audit log, not a best-effort diary.

## Archive

Archiving is visibility, not lifecycle: `RecordsRequest.archivedAt` (nil
= not archived) is set and cleared only by
`RequestWorkflowService.archive` / `.unarchive`, which log a timeline
entry and save as one undoable step; the status and deadlines are never
touched. One rule decides what counts, `Sequence<RecordsRequest>.unarchived`,
and it is applied where the numbers are made rather than per screen:
`DeadlineAgendaService.agenda` (Overdue, Due This Week, Up Next, Needs
Attention), `DashboardMetrics`, `ReportingService` (every report and statistic) and
`deadlineReminders` (notifications). The request list asks
`SidebarItem.listIncludes`, so All Requests and workspaces show
unarchived requests and `SidebarItem.archive` shows only archived ones.
Search deliberately still finds archived requests. Export carries the
date in an Archived column and Import reads it back; backups copy the
store, so they need nothing extra.

## AI assistants (MCP)

Assistants reach Custodian through the Model Context Protocol, without a
second copy of the library and without a network listener:

```
assistant ──stdio JSON-RPC──▶ custodian-mcp ──Mach port (App Group)──▶ Custodian.app
 (Claude, Codex…)              (Contents/MacOS)                          AssistantHub → MCPServer
                                                                         → CustodianAssistantToolbox
                                                                         → RequestWorkflowService
```

- **`custodian-mcp`** (`CustodianAssistantBridge/`, its own tool target,
  embedded by a Copy Files phase) is a pipe. It forwards each line,
  unchanged, to the running app, opens the app in the background (`open
  -g`) when it isn't running, and answers by itself, with an explanation
  the assistant can relay, when access is off or the app can't be reached.
  It never opens the store, so the app stays the only writer. It isn't
  sandboxed (hardened runtime only), because it runs with the assistant's
  own file access: a `path` in `attach_file`, `file_correspondence`,
  `plan_import` and `import_requests`, and in each of `bulk_attach`'s
  `files`, is turned into the file's bytes here, since the sandboxed app may not
  open a path the user never chose. It replays the assistant's
  `initialize` if the app restarts mid-session.
- **The link** (`Shared/AssistantWire.swift`, compiled into both) is a
  `CFMessagePort` named `<App Group>.assistants`; a sandboxed app may
  publish a port only under its App Group. Each exchange is short: submit
  returns a ticket at once and the helper polls collect until the answer
  is ready, so the main run loop is never blocked, even while a change
  waits for the user's approval. The port is published only while
  Settings → Assistants allows access (`AssistantHub.refreshListener`).
- **`AssistantHub`** (`Core/Services/Assistants`) is the one gate. In
  order: unknown tool; access off; app locked; reads run; read-only mode
  refuses changes; an `idempotency_key` already used replays its result;
  the rate limit (120 changes a minute, all assistants together; imports
  and uploads exempt); the tool prepares the change
  (validates, describes it); `expected_version` must match; in approve
  mode the `AssistantChangeApprover` (an `NSPanel`, so it works with no
  window open) must say yes within 120 seconds, and the version is checked
  again after; then the change runs between two `RequestSnapshot`s. Every
  call, allowed or not, lands in `AssistantActivityLog` (a JSON file in
  Application Support, outside the store, newest 2,000).
- **`RequestSnapshot`** captures a request's fields, relationships and
  child rows. Its digest is the request's `version`; two snapshots give
  the diff the approval panel and the log show; and
  `RequestWorkflowService.restore` uses before/after to undo: fields come
  back and only rows added since are deleted. Undo is refused when the
  request has changed since in a way that depends on the change, so it
  never overwrites later work; unrelated later changes stay. Undoing a
  creation deletes the request, so only the user can do it, from the
  Activity window. Files an assistant removes wait 90 days in the
  store's `.Removed` folder, so Undo can bring them back.
- **Large files** go through `AssistantUploadStore`: `begin_upload`,
  `upload_chunk` (in order, up to 8 MiB a piece) and `finish_upload`,
  hashed with SHA-256 as the pieces arrive, up to 200 MB a file and 1 GB
  an import. The helper turns a `path` into an upload by itself. The
  limit is for assistants only; the app's own imports are unlimited.
- **Parity.** `AssistantParity` lists every button, menu item, toggle and
  workflow step in `Features/` and `App/` with the tools that do the same
  or the reason it is the user's alone; `AssistantParityTests` fails when
  something new appears without an entry, and
  `Scripts/mcp-parity-doc.py` writes `Docs/MCP-PARITY.md` from it.
- **`CustodianAssistantToolbox`** (`Features/Assistants`, because it uses
  `DashboardMetrics`) reads the library like a screen does and makes every
  change through `RequestWorkflowService`, so timelines, deadlines and
  reminders follow exactly as if the user had used the sheet. Figures come
  from `DeadlineAgendaService` and `DashboardMetrics`, never recomputed.
  Text from records goes out fenced in `<untrusted-content>`. Assistant ids
  are short digests (`agency-1a2b3c…`) of `PersistentIdentifier`;
  requests use their `uid`.
- **`MCPServer`** is hand-rolled JSON-RPC 2.0 (no SDK dependency):
  initialize with version negotiation (2025-11-25 back to 2024-11-05),
  tools, resources (`custodian://request/{id}`), prompts, ping, batches.

## Follow-up dates and tracking fields

`FollowUpPolicy` (`Core/DeadlineEngine`) is the follow-up rule: the
business day after the due date (the agency has until the end of the due
date itself, so that day is never a follow-up day); for rows
with no statutory clock, twenty weekdays after the last contact; after a
chase sent after the due date, five business days after it
(`chaseWindowBusinessDays`); a manual `followUpOverrideAt` wins unless a
later chase has acted on it; resolved requests owe nothing.

A chase is anything that went out from us (`RecordsRequest.chaseDates`):
an outgoing `EmailMessage`, a timeline entry of a chase kind
(`followUpSent`, `contactLogged`, `appealed`, `litigation`) or an appeal's
`filedOn`. `DeadlineEngine.assessment(for:)` keeps the legal phase
(`.overdue(n)`, which reports and scorecards read through `isPastDue`)
and adds a `Standing`: `.chased(lastChase:until:agencyRepliedAt:)` when
we chased after the due date and the next follow-up date hasn't come (or
the agency has answered since), and `.noLegalDeadline` when the law sets
no deadline (`hasLegalDeadline`). `DeadlineAssessment.isOverdue` is the
actionable rule every count reads: past due and not chased-waiting.
`RequestWorkflowService.logFollowUp` records a `followUpSent` entry and
the next date.

A snooze is not a new field. `RequestWorkflowService.snoozeFollowUp`
writes `followUpOverrideAt` a few days out (`FollowUpPolicy.snoozedDate`
rolls a weekend or holiday on to the next business day), so backups,
export and `set_follow_up` already carry it and no schema version was
needed. It applies only while a follow-up is due, so it can never pull a
date earlier.

"Follow-up due" is one rule, `DeadlineAgendaService.isFollowUpDue`
(the date has arrived and the request isn't archived), and one list,
`DeadlineAgenda.followUpsDue`. Reports, the Snooze menus, the Dock badge
and the menu bar read those; the request list's badge and filter ask the
deadline engine the same question.

## Notifications, the Dock badge and the menu bar

Notifications are decided as values. `RequestWorkflowService
.deadlineReminders` turns the library into `DeadlineReminder`s (response
deadlines, appeal filing windows, follow-up dates), and
`NotificationPlan.notifications` turns those into `PlannedNotification`s:
identifier, wording, the 9 AM it fires, the request it opens and its
category. `NotificationService` only hands them to macOS, so the whole
schedule is unit-tested without a notification center. A follow-up that
falls on the morning of the same request's overdue alert is folded into
that alert. Follow-up notifications carry Snooze actions;
`NotificationResponder` (App) is the notification center's delegate and
routes a Snooze to `snoozeFollowUp` and a click to `AppState.open`.

`DeadlineGlance` is a value copy of the agenda's overdue, due-this-week
and follow-ups-due lists, held by `DeadlineGlanceService`. The workflow
service asks for a refresh wherever it reschedules notifications (every
step that can move a deadline), coalesced to one rebuild per run-loop
turn; `GlanceCoordinator` (App) refreshes it when the day, clock or time
zone changes and sets `NSApp.dockTile.badgeLabel` from
`DeadlineGlance.badgeLabel(for:)`. The `MenuBarExtra` scene renders the
same glance as a standard menu. Because every count is the agenda's, the
badge, the menu bar, the dashboard tile and the list filter cannot
disagree. Neither exists in the test host or the demo library.

Schema V4 added tracking fields to `RecordsRequest` for a records-register
sync that has since been taken out of the app. The fields stay in the
schema so every existing library opens unchanged. `registerID` holds the
request's reference number (see below); `recipient`, `topic` and
`identifiers` are still written through `update_request` and searched;
`channelDetail`, `lastReplyAt` and `agencyStatedDueAt` still show on the
tracking card, where `topic` and `identifiers` now show too (and are
edited in the inspector).

**Schema V9** retires the seven register fields nothing wrote or showed
(`requestTypeRaw`, `requestKindRaw`, `registerStatusNote`,
`fileReferences`, `relatedRegisterIDs`, `registerSyncedStatusKey`,
`registerSyncedAt`) and adds two models. Because dropping a column
drops what is in it, V8 → V9 is a custom stage, and
`RegisterFieldRetirement` (Core/Persistence) does the moving. Before
the schema changes (`willMigrate`, on the V8 models) every request with
anything in those fields gets one note, "Kept from the records
register", holding all seven values word for word, and the fields are
blanked in the same save, so a migration that is interrupted and run
again writes no second note. After it (`didMigrate`, on the live
models) each related-request number that matches another request's
reference number becomes a `RequestLink`; a number that matches nothing
stays in the note. Nothing is deleted.

- `RequestLink` joins two requests: `source` is the later one (the
  follow-up, resubmission, narrowed version or appeal), `target` the one
  it builds on, with a kind and a note. A pair carries one link at most,
  whichever way it points; deleting a request deletes its links and
  leaves the other request alone.
- `ReleaseEntry` is one line of a request's release ledger: the day a
  response arrived and how many pages it released in full, released in
  part and withheld. `ReleaseTotals` adds them up.

**Schema V10** adds batches: one request sent to many agencies. A
`RequestBatch` holds a name, the wording and a note, and
`RecordsRequest.batch` points at it (nullify both ways: removing a batch
ungroups its requests, deleting a request leaves the batch). A batch is
only a grouping. Each request in it is an ordinary request with its own
law, reference number, deadline and timeline, so nothing about deadlines
or reports has a batch-shaped special case.

- `RequestWorkflowService+Batches` makes and changes batches.
  `createBatch` drafts one request per agency (the agency's law, the
  next reference number each) in one save; `markBatchSubmitted` files
  every unfiled request through the same `applySubmission` Mark
  Submitted uses, so each gets its due date from its own law. Every step
  is one Undo.
- `RequestBatchService` reads a batch as a grid of `BatchRow`s and sums
  it into a pure `BatchProgress`. It computes nothing itself: overdue
  days come from `DeadlineAgendaService`, open or resolved from the
  status catalog, pages from `ReleaseTotals`, money from
  `FeeSettlement`. It also writes the progress CSV and one letter per
  agency through `RequestGeneratorService.preferredTemplate`.
- A batch is a sidebar item (`SidebarItem.batch`): the content column is
  the request list scoped to it, and the detail column shows
  `BatchOverviewView` until a request is selected.
- Export and import carry "Batch" and "Batch ID" columns; an import
  joins a batch the library already has (by id, else by name) or makes
  one, and reverting the import removes only a batch it made and
  emptied. A backup is the store itself, so batches ride along.
- The contact log has no model: a call, portal message or conversation
  is a `TimelineEvent` of kind `contactLogged`, so it is sealed like the
  rest of the timeline.

All three go through `RequestWorkflowService` (`+Links.swift`), have
assistant tools with Undo, and the flat export carries page totals and
links (`RequestLinkExport`), which import reads back.

**Blank forms** (`FormTemplate`) are kept on the agency's page; the
Forms sidebar section is gone, the model is unchanged. A form saved
before that with a municipality but no agency is given the one agency
in that municipality at launch (`AgencyForms.placeUnassignedForms`);
where none or several fit, it waits under "forms have no agency" in
Agencies for the user to place. No form is ever removed by this.

A request's **reference number** is the user's own name for it ("R-042"),
stored in `registerID` and unique without regard to case.
`ReferenceNumbering` (`Core/Services`) is the pure rule: new requests
continue the library's most used prefix at its widest width, and a
library with no numbered requests gets none. `RequestWorkflowService`
assigns it in `createRequest` and `duplicate`, and `setReferenceNumber`
refuses a number another request uses; the New Request sheet, the
inspector and the assistant tools (`reference_number`) all go through it.

## Appeals

Appeals are entities, not statuses: an `Appeal` (cascade child of a
request) carries venue, denial date, filing deadline, docket, and outcome,
so a request can go GRC-then-court without losing history. Venue rules
live in the law engine (`AppealVenue`: for OPRA, the GRC and the Superior
Court each have 45 calendar days; FOIA's agency appeal 90; OGIS and
district court none), and
`DeadlineEngine.appealFilingDeadline` is the only place the window is
computed. Filing-deadline countdowns are deliberately calendar-day —
limitations periods don't skip weekends — which is why the appeal badge is
a distinct component from the business-day response badge. Appeal
reminders share the notification pipeline via `DeadlineReminder.Kind` with
a separate identifier namespace.

## Statuses as data

`BuiltInStatus` (fifteen cases, five of them terminal resolutions:
completed, no responsive records, denied, withdrawn, closed) seeds
`StatusDefinition` rows on first launch; seeding also gap-fills statuses
added by app updates and keeps built-in sort order canonical. Users
rename, recolor, and extend the catalog in Settings; requests reference
keys only. `StatusCatalog` is the in-memory index with graceful fallbacks.
Resolution statistics (denial rate, resolved-in-30-days) are computed over
the `isResolution` set, so "no responsive records" is a first-class
outcome rather than a mislabeled completion.

## Data fixups

`SeedService.runDataFixups` applies flag-guarded, idempotent repairs when
a newer app opens an older store (v2: legacy agency phone values moved to
the new fax field; Created timeline events pulled ahead of backdated
submissions). The pattern scales: bump the flag, append the fixup.

## Attachments, OCR, and search

`AttachmentStore` (actor) owns a content-addressed directory tree
(`UUID/filename`) in Application Support; referenced files use
security-scoped bookmarks. `OCRCoordinator` serializes extraction:
PDFKit text layer first, Vision `RecognizeTextRequest` for scans and
images, plain reads for text/EML — behind the `OCRProviding` seam so an
AI-enhanced provider can replace it.

Acrobat PDF portfolios (a cover page plus the real documents as embedded
files) are unpacked as they arrive. `PDFPortfolio` (pure, Core Graphics +
PDFKit) reads the catalog's `/Collection` and `/EmbeddedFiles` name tree
in the portfolio's own `/Sort` order and builds one ordinary PDF with a
bookmark per document. `PortfolioUnpacker` (built in `AppEnvironment`,
used by `RequestWorkflowService.attachFiles`/`attachData` and the import
engine's filing) swaps the attachment's file for that PDF in place and
keeps the portfolio, byte for byte, at `UUID/Original Portfolio/filename`
in the same folder, so removal, revert and backup treat the two as one.
Files inside that can't be pages become attachments of their own. The
attachment keeps the original's SHA-256, so the same portfolio is still
recognized as already filed. No schema change: the kept original is
found by its path. The Documents library offers a one-time pass for
portfolios filed before this.

Every PDF is also checked for failed redactions (a box, white-out or
highlight over text that is still in the file). `RedactionScanner` (pure:
PDFKit + Core Graphics) does the looking; `RedactionCheckService` (built
in `AppEnvironment`) runs it off the main actor for each document handed
to `OCRCoordinator.enqueue` (the `onEnqueued` seam: attach, import,
portfolio unpack) and once at launch for PDFs with no result yet. The
check only flags: no file is changed and nothing is written to the
library. Results (page numbers and counts, never text) live in
`Caches/Custodian/RedactionChecks.json`, keyed by the file's SHA-256 with
the file's size and the scanner's version, so they are outside every
backup and are redone when the file or the scanner changes. Views read
`redactions.result(for:)`.


### Printing (`Core/Print`, `Features/Print`)

Every printout and PDF goes through one engine. `PrintProfile` (Codable,
persisted as JSON in `AppSettings.printProfileJSON`) holds every Settings →
Printing choice; the print dialog edits a copy for one job. A surface
builds a `PrintDocument` (title and blocks: headings, paragraphs, key/value
rows, tables, bullets) with a builder (`LetterPrintBuilder`,
`CaseFilePrintBuilder`, `CoverSheetPrintBuilder`, `AgencySummaryPrintBuilder`,
`DocumentIndexPrintBuilder`) that decides *what* prints, including the
sections switches and private-note redaction. `PrintPaginator` (CoreText,
nonisolated) sets blocks on pages as drawing operations in top-down
coordinates: long text breaks at a line, table rows never split and the
header repeats, the letterhead sits on page one. `PrintStamper` draws the
page furniture on any page (banner, header and footer with tokens, date,
"Page X of Y", `BatesNumbering` page ID, diagonal watermark) in the outer
edge, so `PrintEngine.stamp` can put the same furniture on an existing PDF
(a report rendered by `ReportPDF`, a received record loaded by
`PrintSourceLoader`) without redrawing its pages. `PrintService` (MainActor,
in `AppEnvironment.printing`) turns a `PrintJob` into an `NSPrintOperation`
over `PrintPagesView`, with `PrintOptionsAccessory` re-rendering the preview
as options change, or into a saved PDF; a surface never talks to AppKit
printing directly. The sandbox needs `ENABLE_RESOURCE_ACCESS_PRINTING`
(`com.apple.security.print`) or macOS offers the app no printers.
File → Print… is a `PrintCommand` focused value that each printable screen
publishes.

### Response intake

A reply dropped on a request (or added with Add Files) is filed by
`RequestWorkflowService.attachFiles` as always, so fingerprinting, the
redaction check, portfolio unpacking and the tripwire run unchanged.
`ResponseIntakeService` (`Core/Services/Intake`, built in
`AppEnvironment`) wraps that step: it notes which documents are new,
reads emails at once and other files when `OCRCoordinator
.onTextExtracted` reports their text, and keeps what each proposes in
memory per request (`suggestions(for:)`), which `ReplySuggestionBanner`
shows. Nothing is stored and there is no schema change: a suggestion
is a convenience, and any filed document can be read again.

`ReplyReader` does the reading and never writes. Given a
`ReplyDocument` (text, name, an email's date) and `ReplyFacts` (the
request as it stands, so nothing recorded is proposed twice) it
returns a `ReplyReading`: the reply's date and a list of
`ReplyProposal`s, each a `ReplyChange` (acknowledge, extend, stated
due date, fee, exemption, release, respond) with the sentence it came
from. Dates are found by `ReplyDateFinder`; fees by the import
classifier's `DocumentClassifier.labeledFee`; exemptions by the law
provider (`PublicRecordsLaw.exemptionsCited(in:)`, implemented once in
`ExemptionFinder` over each provider's own catalog). An extension's
date is the one the letter names, else the provider's tier through
`DeadlineEngine.extensionDueDate`, else a day count added to the
current due date by `DeadlineEngine.date(byAdding:to:lawID:)`. The
reader does no date arithmetic of its own.

`ReplyReviewModel` is the Review Reply sheet's state: nothing ticked
to begin with, values correctable. `ResponseIntakeService.apply`
makes each accepted change through the workflow step its own sheet
uses (`recordReply`, `grantExtension`, `setAgencyStatedDueDate`,
`addFee`, `recordExemption`, `recordRelease`, `recordResponse`),
dated the day of the reply, the outcome last. Each is its own Undo
step. It is all on-device text matching; no model and no network.

`SearchService` scans fetched models in memory (title, request text, tags,
agency fields, OCR text, email bodies, notes, templates) — instant at
personal-library scale, and the single choke point where an inverted index
would slot in if the corpus grows. The ⌘K palette uses it for every kind
of record (a few hits of each kind), and the request list's search field
uses its `searchableText(of:)`, so both find a request by the same text.

### Request filters and smart lists

`RequestFilter` (`Core/Services/RequestFilter.swift`) is what a request
list is narrowed to: the quick filter (Open, Overdue, …), any number of
criteria (status, agency, law, tag, county, municipality, date filed,
assignee, has fees, records received) and the search text. It is a pure
`Codable` value: `matches(_:asOf:calendar:)` decides over
`RequestFilterValues`. `RequestFilterService` (built in `AppEnvironment`)
captures those values per request, asking `DeadlineAgendaService` for
overdue and due this week, `DeadlineEngine` for follow-ups and
`StatusCatalog` for open or closed, so a filtered list can't disagree
with the Dashboard or the reports. Date Filed reuses `ReportDateRange`
(whole calendar days, both ends included).

`AppState.requestFilter` is the filter in use; `RequestFilterBar` edits it
and `RequestListView` applies it through the service. A smart list
(`SmartList`) is a named filter, stored as JSON in
`AppSettings.smartListsJSON` and carried in backups by
`SettingsSnapshot.smartLists`: no schema change. It shows in the sidebar
as `SidebarItem.smartList(id)`, scoped like All Requests. Selecting one
loads its filter and leaving it clears the filter
(`AppState.sidebarSelectionChanged`). To add a criterion: a
`RequestFilterCriterion` case, its field on `RequestFilter` (decoded with
a default), its line in `matches`, and its chip and editor in
`RequestFilterBar`.

## Generation

`TemplateRenderer` performs `{{TOKEN}}` substitution and reports unresolved
tokens; `RequestGeneratorService` builds the token context from request +
agency + settings. The `DocumentComposing` protocol is the composition
seam: the app ships the deterministic `TemplateComposer`, and a smarter
composer would conform to the same protocol. Built-in templates are seeded
by `SeedService` with stable identifiers (ten for OPRA and FOIA, and three
written for any law), so
app updates add new built-ins without touching a user's edits. PDF output goes through `PDFRenderer`
(ImageRenderer → CGContext, no third-party PDF code).

The any-law templates (`RequestTemplate.anyLawID`) name no statute. Their
`{{LAW_NAME}}`, `{{LAW_CITATION}}`, `{{CUSTODIAN_TITLE}}`,
`{{RESPONSE_DEADLINE_SENTENCE}}` and sibling tokens are filled from the
request's provider: `LawLetterContext` (a pure value type in the law
engine) decides the wording, and `RequestGeneratorService.lawValues` maps
it to tokens. Which template a request starts from is one function,
`RequestGeneratorService.preferredTemplate` (tailored to the agency, then
written for the law, then any-law), used by Letters' default selection
(`LetterTemplateChoice`), the Filing Helper and `generate_letter`; `appealTemplate` does the same for an
appeal and returns nothing for a venue marked `isCourt`.

## Intelligence

`Core/Services/AI` holds **`RequestIntelligenceProviding`**, the
product-facing contract: extract request fields from prose, draft
follow-ups, refine letters, suggest import mappings. The shipping
implementation is `AppleRequestIntelligence`, built on the
FoundationModels framework (macOS 26+): on-device, free, private, with
guided generation (`@Generable`) for structured outputs.
`RequestIntelligenceFactory.make()` returns nil on Macs without Apple
Intelligence, and every ✨ affordance hides itself. There is no generic
provider layer and no cloud provider.

Feature seams that accept a smarter implementation without UI changes:
`DocumentComposing` (generation), `OCRProviding` (text extraction), and
`RequestIntelligenceProviding` itself.

## Import / export / reports

`ExportService` projects requests into a flat, Codable
`RequestExportRecord` (the stable export/import vocabulary) and encodes
CSV (with a UTF-8 byte-order mark, so Excel reads it) and JSON.

Reports live in `Core/Services/Reporting`. `ReportingService` (built in
`AppEnvironment`) turns each request into a `ReportFact`: a plain,
Sendable snapshot whose deadline compliance and overdue days come from
`DeadlineAgendaService`, business days from `DeadlineEngine`, fees from
`FeeSettlement` and statuses from `StatusCatalog`, so no view ever
recomputes a deadline. `ReportEngine` is pure: it filters facts with a
`ReportFilter` (archived requests out unless asked), then lays them out
as a list of requests, groups with `ReportMeasure` figures, or a dated
chronology, returning one `ReportResult` that the table, chart, PDF,
printout, CSV and the assistants' `run_report` all read.
`ReportStatistics` builds the Statistics page from the same measures,
and `AgencyScorecard` (via `ReportingService.scorecard(for:)`) builds an
agency page's Track Record and the editor's one-line hint from them too,
so an agency's figures agree wherever they appear.
`ReportLibrary` holds the built-in `ReportDefinition`s (ids never
change); saved definitions are JSON in `AppSettings.savedReportsJSON`,
decoded tolerantly so a newer build's fields are dropped rather than
fatal, and carried in backups through `SettingsSnapshot`.

Every import goes through `ImportEngine` (`Core/Services/Import`, built
once in `AppEnvironment`), whether it starts from the Import sheet, the
Setup Assistant, a window or Dock drop, the Shortcuts action
(`ImportIntoCustodianIntent`, which gets the environment through
`AppDependencyManager`) or the AI-assistant tools. Each run is one
`ImportBatch`: every row it creates carries the batch's ID, and fields it
fills on existing requests are logged with their old values, so
`ImportEngine.revert(_:)` can take the whole import back at any time
(File → Import History). Directly after an import, one Undo action does
the same; the context's undo manager is detached while the import writes.

- **Requests.** `ImportService` reads the table (CSV/TSV, `XLSXReader`,
  JSON, pasted text) into an `ImportPreview` and guesses the mapping from
  header aliases; `ImportMappingPresets` remembers the user's mapping per
  set of headings. `RequestImportPlanner` is the pure dry run: status
  wording through `StatusMapper`, agency names through `AgencyMatcher`
  (abbreviations, dotted initials, token similarity; 0.85 automatic, 0.72
  suggested), dates through `ImportDateParser`, and dedupe tiers (unique
  ID; confirmation number at the same agency; title + agency + filed date;
  below those, "looks similar" rows a person decides).
  `ImportEngine.applyRequests` writes the plan through `RequestRowWriter`.
- **Documents.** `DocumentScanner` walks files, folders, zips (`ZipReader`,
  in-process) and mail (`MailFile`: .eml/.emlx with attachments) off the
  main actor (`@concurrent`), hashing (`FileHasher`, SHA-256) and reading
  text (PDF text layer, OCR when asked). `DocumentMatcher` scores each
  item against `RequestFacts`, strongest evidence first: folder names,
  numbers in names, subjects and text, email threading, agency and date.
  0.85 or more files it, 0.6–0.85 files it flagged `needsReview`, below
  that it goes to the Inbox. `DocumentClassifier` names the kind and
  suggests status, fee and response changes, applied only when ticked.
  `ImportEngine.importDocuments` files the plan in saves of 25, skipping
  hashes already in the library; the plan and decisions are kept in
  `ImportBatch.resumeData`, so `resume(_:)` carries on after a quit.
- **Sample data** (`ImportEngine+Sample`) is an ordinary request import of
  an invented sheet; removing it is a revert.

The Import sheet (`Features/Import`) is a thin view over `ImportFlowModel`;
the review tray is `DocumentFilingMenu` in Documents.

## Where the library lives

`LibraryLocation` (Core/Persistence/LibraryStore.swift) is the one answer:
the App Group container's `Library/Application Support/default.store` when
the build carries its group (SwiftData's default put it there from 1.2),
the app container's Application Support otherwise. Attachments,
preferences and restore staging stay in the app container. At launch,
`AppEnvironment.live()` runs, in order: the legacy-container copy, a staged
restore, `LibrarySafety.adoptContainerStoreIfNeeded` (a library still in
the app container is copied over, never over an existing store),
`LibrarySafety.takeSafetyCopy` (a SQLite-backup copy of a non-empty
library into `Safety Copies`, newest seven), then the open. A store that
won't open is copied into `Unopened-<timestamp>` and the app runs on an
empty in-memory library that says so. Nothing in this path deletes or
replaces a store that exists.

## Backup & restore

`BackupService` (actor) exports the whole library as one zip whose layout
mirrors a hand-copied container (`Database/` + `Attachments/Attachments/` +
`Manifest.json` + `Settings.json`), so hand-made archives restore
identically to app exports. Compression is in-process
(`NSFileCoordinator` `.forUploading`); extraction shells to `ditto`
strictly inside the sandbox container (the zip is first copied in, because
Powerbox grants don't extend to child processes). Restores never swap
files under a live `ModelContainer`: the validated payload is parked in
`Application Support/PendingRestore`, and
`applyPendingRestoreIfNeeded()` — called from `AppEnvironment.live()`
before the container is built, with the store directory from
`LibraryLocation` — moves the current store and attachments
into a `PreRestore-<timestamp>` safety folder, promotes the staged data,
and lets the app open normally.

## Security posture

Sandboxed, hardened runtime, user-selected file access only. The one
outgoing-network entitlement (`ENABLE_OUTGOING_NETWORK_CONNECTIONS`) serves
Settings → Agencies → Refresh from FOIA.gov, a read-only download that
runs only when the user presses it (`FederalDirectoryStore`, below);
update checks go through Sparkle's own XPC services. The App Group
entitlement exists only so the app may publish the assistants' local
port; the `custodian-mcp` helper is unsandboxed (hardened runtime) and
never opens the store. Data at rest is protected by the app container and
FileVault; `AppLockService` (LocalAuthentication, Touch ID with password
fallback) gates the main window, the Settings window and the menu
commands. Security-scoped access to linked files is opened at most once
per file and closed when the attachment goes away (`SecurityScopedAccess`).
If a future requirement demands application-level encryption at
rest, the seam is `PersistenceController` — swap the store configuration
without touching features. See [SECURITY.md](SECURITY.md).

## Navigation and menus

`SidebarItem.fixedDestinations` (`SidebarDestinations.swift`) is the one
list of fixed sidebar destinations (six: Dashboard, All Requests,
Documents, Reports, Agencies, Letters), their titles, symbols and ⌘-digit
shortcuts; the sidebar and the Go menu both read it, so shortcuts always
count down the sidebar. Contacts have no section of their own: they are
listed on their agency's page (`AgencyContactsSection`) and edited in a
sheet (`AppState.contactBeingEdited`, `AppState.open(_: Contact)`).
Letters is the template list beside either the filled letter or the
template's wording (`AppState.letterPane`); `AppState.composeLetter(for:)`
is the one way a screen starts a letter for a request, and
`LetterTemplateChoice` picks the template it lands on. The Dashboard
shows only today's work; analysis belongs to Statistics
(`ReportingService`). `AppCommands` adds the File, Edit, Request, Go and
Help commands and disables them while the app is locked; the Request
menu reads the focused request's actions (`FocusedValues.requestActions`),
so each item is dimmed when it doesn't apply. `NavigationRestoration`
turns the sidebar selection and selected request into strings kept in
scene storage, and back on relaunch; anything deleted since restores to
nothing rather than to a dead model, and the key of a section since
merged into another (`contacts`, `generator`, `templates`) restores to
the section that took it in.

The Setup Assistant (`Features/Setup`) is a sheet on the main window. It
opens by itself when the library is empty and `AppSettings.setupCompleted`
is false, keeps its step in `AppSettings.setupStep` so a quit resumes it,
and writes straight to the same settings the Settings window shows.

The Settings window (`Features/Settings`) is a sidebar of panes beside the
selected pane, like System Settings. `SettingsPane` (`App/SettingsPane.swift`)
is the list: each case carries its title, symbol, sidebar group and the
words its search matches, and `AppState.settingsPane` is the pane on
screen, so any screen can open Settings on a particular pane. Adding a
pane is one case there and one view file. Preferences live in
`AppSettings`; each one is either carried in backups by `SettingsSnapshot`
or named in `SettingsTests.notBackedUp` with the reason, and a test fails
when a new one is neither.

## Choosing from long lists

Anything chosen from a list that grows with the library (agencies,
requests, tags) or is long by nature (the laws) uses the searchable
pickers in `Features/Shared`, never a pop-up `Picker` or a `Menu` with one
item per record: with a few hundred records those open taller than the
screen. `SearchablePicker` (one value) and `SearchableMultiPicker` (a set)
open a popover with a search field, a short suggested section and the full
list; `AgencyPicker`, `RequestPicker` and `LawPicker` in
`LibraryPickers.swift` are the ready-made ones. What typing matches is one
pure function, `ChoiceSearch` (`Core/Utilities`): every typed word must
match, in any order, ignoring case and accents, and initials find an
agency. The suggestions come from `ChoiceSuggestions` (`Core/Services`),
derived from the requests themselves, so nothing is stored. A plain
`Picker` stays right for short fixed lists: statuses, workspaces, methods.

## Demo library (DEBUG)

`DemoLibrary` (`Core/Persistence/DemoLibrary.swift`, compiled only in
DEBUG) answers the `-demoData` launch argument: `CustodianApp` builds an
in-memory environment, and the library is filled through the real
`RequestWorkflowService`, so deadlines, statuses and timelines come
out exactly as the app would write them. Every agency, person and document
is fictional. Launch arguments pick the appearance, screen, request,
filter, window size and a quit timer, and can start from an empty
library, open the Setup Assistant at any step, or run the Import sheet to
any stage over invented files; `Scripts/capture-screenshots.sh`
uses them to regenerate `Docs/Screenshots/` without sending any input
events. `PreviewSampleData` remains the smaller fixture for SwiftUI
previews.

## Software updates

`UpdateService` (Core/Services, built in `AppEnvironment.live()`) wraps
Sparkle's `SPUStandardUpdaterController`. Sparkle is the one third-party
package. `UpdateAvailability` is
the pure rule for whether a copy may update: only a Release build with the
release bundle identifier, an HTTPS feed and a real EdDSA public key; the
test host, previews, Debug and CI builds get an inert service. The feed
(`SUFeedURL`) is the `appcast.xml` attached to the latest GitHub release;
`Custodian-Info.plist` requires a signed feed, verifies the archive before
extraction, turns system profiling off, and routes installation and
downloads through Sparkle's XPC services, so update checks don't use the
app's own network entitlement. Settings → General → Software Update and
Custodian → Check for Updates… are the only UI. Releases are cut with
`Scripts/release.sh` and `Scripts/publish.sh`; see
[Docs/RELEASING.md](Docs/RELEASING.md).

## Federal agency directory

`FederalAgencies.json` (Resources) is generated by
`Scripts/federal-directory/build.py` from a full sweep of FOIA.gov's
`agency_components` API, merged with curated records and per-agency
appeal rules (`appeals.json`). `FederalAgencyDirectory` decodes it (v1
files still decode; every v2 field is optional). `FederalDirectoryStore`
(`@MainActor @Observable`, on `AppEnvironment`) serves the bundled copy
or a refreshed one cached in Application Support. A refresh pages
through the API with a `FOIAGovFetching` fetcher (URLSession in the app,
a fake in tests), maps each page with `FOIAGovDirectoryMapper`, and
merges by FOIA.gov id so curated names, channels and appeal data win.
The API key is FOIA.gov's `DEMO_KEY` or the user's own, kept by
`FOIAGovAPIKeyStore` in the Keychain. No schema change: importing copies
the record into ordinary `Agency` fields.

The **Filing Helper** (`FilingHelperSheet`) is offline: `FilingPacket`
turns a request and the requester settings into the boxes portals ask
for, and `FilingDestination` orders the FOIA.gov form, the agency portal
and email. FOIA.gov has no submission API, so nothing is submitted.

## Testing

`CustodianTests` (Swift Testing; 699 `@Test` declarations on 2026-11-30, more cases once parameterized) covers the
highest-risk logic: holiday
rules (including observation shifts and NJ's Juneteenth) for every
jurisdiction, business-day arithmetic, every provider's clock, tiers,
tolling and draft checks, assessment phases,
CSV round-trips (including CRLF grapheme handling), template rendering,
EML parsing (folded headers, RFC 2047), the import engine (mapping, dates,
agency matching, document filing, revert, a 5,000-file scale test run on
request), PDF portfolios, the federal directory and Filing Helper, reference
numbers, the follow-up policy, OPRA/FOIA due dates across Thanksgiving
and Christmas,
seeding idempotence, migrations on disk, backup and restore, dashboard
and report metrics, search, navigation restoration, security-scoped access,
the full workflow service against in-memory stores, and every assistant
tool, gate and the parity list (the App Group port test runs only in a
build signed with the App Group). The XCTest host
runs on an in-memory library, so a test run can never open a real store.
UI remains thin by design; logic lives where tests can reach it. Build and
test commands are in [CONTRIBUTING.md](CONTRIBUTING.md#build-and-test).

## Conventions

- One primary type per file; files grouped by feature, not by kind.
- Raw values persisted by SwiftData are append-only — never change one.
- Services take `ModelContext` as a parameter; only views own contexts.
- Every user-visible mutation goes through a service that logs the
  timeline event and saves.
