# Custodian User Guide

How to use each part of Custodian, from a first request to an appeal.
Screen names and menu items match the app as of version 1.1. The images
come from the built-in demo library, so every agency and record in them is
invented.

- [The window](#the-window)
- [First launch](#first-launch)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Dashboard](#dashboard)
- [Requests](#requests)
- [A request, step by step](#a-request-step-by-step)
- [Appeals and the exemption ledger](#appeals-and-the-exemption-ledger)
- [Documents](#documents)
- [Search and the command palette](#search-and-the-command-palette)
- [Reports](#reports)
- [Workspaces](#workspaces)
- [Agencies and contacts](#agencies-and-contacts)
- [Generator, templates and forms](#generator-templates-and-forms)
- [Records register](#records-register)
- [Import and export](#import-and-export)
- [Settings](#settings)
- [Apple Intelligence](#apple-intelligence)

## The window

Custodian has one main window in three columns, like Mail:

1. **Sidebar.** The library (Dashboard, All Requests, Documents, Search,
   Reports), your workspaces, the directory (Agencies, Contacts) and
   authoring tools (Generator, Templates, Forms).
2. **Content column.** What the sidebar item lists: requests, document
   filters, agencies, templates, report kinds, and so on.
3. **Detail column.** The selected item. Requests also have an inspector
   on the right (View → Show Inspector, or the Inspector toolbar button).

Custodian reopens to the sidebar section and request you were last on.

## First launch

On first launch Custodian sets up:

- the fifteen built-in statuses (Draft through Litigation),
- ten built-in templates: the standard OPRA request, the commercial-use and
  criminal-conviction certifications, an OPRA follow-up, the GRC denial of
  access complaint, the Special Service Charge challenge, and the standard
  FOIA request, FOIA administrative appeal, FOIA fee-waiver request and
  Still-Interested response,
- a starter workspace, **Municipal Requests**.

Then open **Settings → General** and enter your name, address, email and
phone. Generated letters fill them in.

## Keyboard shortcuts

These come from the app's menu commands (`Custodian/App/AppCommands.swift`
and the standard SwiftUI command groups it installs).

| Shortcut | Action | Menu |
| --- | --- | --- |
| ⌘N | New Request | File |
| ⇧⌘N | New Workspace | File |
| ⇧⌘I | Import… | File |
| ⇧⌘E | Export… | File |
| ⌘K | Search Everything… (command palette) | Edit |
| ⌘1 | Dashboard | Go |
| ⌘2 | All Requests | Go |
| ⌘3 | Documents | Go |
| ⌘4 | Search | Go |
| ⌘5 | Reports | Go |
| ⌘6 | Agencies | Go |
| ⌘7 | Contacts | Go |
| ⌘8 | Generator | Go |
| ⌘9 | Templates | Go |
| — | Forms (no shortcut; only the first nine destinations get one) | Go |
| — | Archive | Go |
| ⌃⌘A | Archive (or Unarchive) the selected requests | Request |
| ⌃⌘S | Show/Hide Sidebar | View |
| ⌃⌘I | Show/Hide Inspector | View |
| ⌘, | Settings | Custodian |

Inside the app:

| Key | Where | Action |
| --- | --- | --- |
| Delete | Request, agency, contact, template or form list | Delete the selected item (asks first) |
| Space | Documents | Quick Look the selected document |
| ↑ / ↓, Return | Command palette | Move through results, open the highlighted one |
| Return | Note field on a request | Add the note |
| Return / Esc | Sheets | Confirm / Cancel |

While the app is locked (Settings → Security), every menu command is
disabled.

## Dashboard

![Dashboard](Screenshots/dashboard.png)

The dashboard is the whole practice at a glance:

- **Up Next** (content column): every running deadline in order, overdue
  first, with business-day countdowns, and appeal filing windows as
  calendar-day countdowns ("36 days to file").
- **Stat cards:** open requests, due this week, overdue (and how late the
  oldest is), fees paid, average and median response time, denial rate,
  appeal rate, and requests resolved in the last 30 days. Hover a card for
  what it counts.
- **Charts:** requests per month, requests by status (hover the donut for
  a readout), and the most-requested agencies.
- **Exemptions Cited:** each exemption agencies have claimed against you,
  how often, and your win rate when you challenged it.
- **Needs Attention** and **Recently Resolved** lists, each with a Show All
  link.

If a records register is set up, a **Sync Register** button appears in the
toolbar.

## Requests

![All Requests](Screenshots/requests.png)

**All Requests** lists every request; a workspace in the sidebar lists only
its own. Each row shows the agency, the date, the status, a deadline badge
(days left, due today, or days over), a follow-up badge when one is due,
an R-number chip for register rows, and a paperclip count.

Toolbar controls on the list:

- **Workspace** — switch between all requests and one workspace.
- **Sort** — Date Submitted, Due Date, Days Overdue, Agency, Status or
  R-Number, ascending or descending (remembered).
- **Filter** — All, Open, Due This Week, Overdue, Follow-Up Due, Drafts,
  Closed.
- **Filter requests** field — matches titles and agencies.

Right-click a request to duplicate it, move it to another workspace (or to
No Workspace), archive it, or delete it. Deleting also removes its
attachments and filed correspondence.

### Archive

Archive a request you've given up on, or no longer want to see, without
deleting it: right-click and choose **Archive**, press ⌃⌘A, click the
archive button in the toolbar, or drag requests onto **Archive** in the
sidebar. Several selected requests archive together, and ⌘Z undoes it.

An archived request leaves All Requests and its workspace and stops
counting anywhere: the dashboard tiles, Up Next, Needs Attention, the
charts, Reports, workspace badges and deadline reminders all leave it out.
Nothing else about it changes; its status, deadlines, files and history
stay as they were, and its timeline notes when it was archived.

**Archive** appears at the end of the sidebar's first section while
anything is archived. Search and the command palette still find archived
requests (marked "Archived"). Open one and click **Unarchive** in the
banner, or press ⌃⌘A, to put it back exactly as it was. Exports include
archived requests unless you turn off **Include archived requests**, with
the archive date in an Archived column that Import reads back.

## A request, step by step

![Request detail](Screenshots/request-detail.png)

1. **Create** with ⌘N. Pick the agency (its governing law, custodian and
   venue fill in), the workspace and the governing law, and describe the
   records. The editor lints the draft against the law: under OPRA's 2024
   amendments it flags correspondence requests without named people,
   subject and time period, camera-footage requests without an incident or
   date window, the appeal tradeoff of anonymous requests, and commercial
   use without certification. FOIA requests add a fee category and an
   expedited-processing request.
2. **Generate** the letter (toolbar → Generate) and send it by **Email**
   (Apple Mail, Outlook or your default client), through the agency's
   **Portal** (the letter is copied for you and the portal opens), by fax,
   mail or in person.
3. **Mark Submitted…** records the date, method and confirmation number.
   The deadline engine computes the statutory due date: 7 business days on
   the New Jersey holiday calendar for OPRA, 20 working days on the
   federal calendar for FOIA.
4. **Grant Extension…** records the new date. For OPRA you can pick a 2024
   statutory track (14 business days for redaction, 21 for records in
   storage, 14 for commercial requests) and the date the custodian's notice
   arrived; notice after the original seven-day window is flagged as
   deemed-denial evidence. FOIA offers the 10-working-day unusual
   circumstances extension.
5. **Record Response…** with an outcome: records provided, partial
   response (keeps the request open), no responsive records, or denied.
6. **Add Fee…** records estimates, charges, payments, refunds and waivers.
7. **Appeal…** appears once a request is resolved against you (see below).

Every step lands on the request's **timeline**, in date order even when you
log history after the fact. The detail also holds:

- **Tracking** — agency, channel, filing date, receipt number, statutory
  and agency-stated due dates, status, last reply and the follow-up date
  (set a date by hand from the calendar menu on that row, or go back to the
  computed one). Register rows add R-numbers, related rows and Hub files.
- **Records Requested**, **Attachments** (drop files or click Add Files),
  **Correspondence** (drag `.eml` messages from Mail or Outlook), **Notes**,
  **Fees** and **Exemptions Cited**.

The **inspector** edits the workspace, agency and venue, submission method
and confirmation number, a manual deadline override (which wins over
extension and statutory dates), assignee, reference URL, commercial use,
records received, tags, FOIA fee category and expedited flag, and the
governing law.

When incoming mail or a scanned letter asks whether you are "still
interested", demands you narrow the request, or threatens to close it,
Custodian logs a flagged timeline event, notifies you, and the
Still-Interested Response template is ready to answer it.

## Appeals and the exemption ledger

Record each exemption the agency cites under **Exemptions Cited**: OPRA
categories and FOIA (b)(1)–(b)(9) come from a catalog, anything else with
**Other…**. Then **Appeal…** opens an appeal in one of the law's venues:

| Law | Venue | Filing window |
| --- | --- | --- |
| OPRA | Government Records Council | none fixed |
| OPRA | Superior Court of New Jersey | 45 calendar days from the denial |
| FOIA | Agency administrative appeal | 90 days (statutory floor) |
| FOIA | OGIS mediation | none fixed |
| FOIA | Federal district court | none fixed |

The appeal card tracks the venue, denial date, filing deadline (on the
dashboard, list and notifications), docket number and outcome:
**Mark Filed…** moves the request to Appealed, **Record Decision…** settles
the linked exemption claims and moves the request on, and an appeal can be
withdrawn or deleted. A request can go to the GRC and then to court without
losing either record.

## Documents

![Documents](Screenshots/documents.png)

Every document filed on any request, as Quick Look thumbnails. Filter by
workspace and kind (PDF, image, audio, video, archive, text, other), sort,
or filter by name. Press Space to preview. Right-click to open, show in
Finder, re-run text recognition, go to the owning request, or remove the
file from Custodian. Emails stay in their request's Correspondence.

Text in PDFs is read from their text layer; scans and images go through
on-device text recognition (Vision). Either way the text feeds search.

## Search and the command palette

⌘K opens the palette from anywhere: type, use ↑/↓, press Return. The
**Search** section is the full version, covering requests, agencies,
contacts, attachments (including recognized text), emails, notes and
templates. Choose which kinds of item to include, then narrow requests by
status, municipality, county, assignee, tag, a submission date range, "has
fees" and "records received".

## Reports

Four reports, each previewed in the app and exported as CSV or PDF:

- **Request Summary** — every request with status, dates and outcomes (also
  exports Excel-flavored CSV, JSON and Markdown),
- **By Agency** — volume, open counts and response times per agency,
- **Fee Ledger** — every fee entry,
- **Monthly Activity** — requests per month over the trailing year.

The **Scope** picker narrows a report to one workspace or to requests in no
workspace.

## Workspaces

Workspaces group requests by matter (an incident, a lawsuit, a town). Create
one with ⇧⌘N or **New Workspace…** in the sidebar; choose a name, summary,
icon, color, and the default law for new requests. Right-click a workspace
to edit, archive (or unarchive) or delete it; deleting a workspace also
deletes its requests, and the confirmation says how many. Archived
workspaces leave the sidebar list and collect under **Archived**.

## Agencies and contacts

**Agencies** is your directory of public bodies: custodian, email, phone,
fax (a first-class OPRA channel), website, submission portal, mailing
address, preferred submission method, appeal office, notes, and which law
governs its requests. Picking a federal agency on a request makes it a FOIA
request automatically. **Add Federal Agencies…** browses a bundled, sourced
directory of 31 federal FOIA offices; nothing is added until you choose.

**Contacts** are people (clerks, liaisons, lawyers), optionally tied to an
agency or workspace.

## Generator, templates and forms

The **Generator** fills a template with the request, agency and your
requester details, shows a live preview, lists any placeholders it could
not fill, and can export a PDF, start an email, copy the text, or **File on
Request** to keep the letter with the request.

**Templates** are the letters behind it, grouped by kind (request letters,
certifications, follow-ups, appeals, other). Built-in templates are marked
and can be duplicated; your own templates are edited in place, with
`{{TOKEN}}` placeholders that the Generator fills (the editor lists them). **Forms** stores municipalities'
official request forms as files, so each is added once.

## Records register

![Records register](Screenshots/register.png)

If you keep a register of every request filed (`REGISTER.csv`, one row per
R-number), point **Settings → Register** at it. Custodian creates a request
per row (with a backdated timeline), adopts requests you entered by hand
when the receipt number or venue, subject and date match, updates changed
rows in place, and never overwrites a status you changed in Custodian.
Choose the Hub folder too and each request's files open from its Tracking
card. Sync runs at launch, from **Sync Now** in Settings, and from the
dashboard's **Sync Register** button.

The follow-up date is the business day after a request falls due (or after
a later date the agency stated); for enquiries with no statutory clock it
is twenty weekdays after the last contact. The **Follow-Up Due** list filter
shows what to chase.

## Import and export

**Import…** (⇧⌘I) reads CSV or JSON, previews the first rows, guesses the
column mapping (or asks Apple Intelligence to), and imports into a
workspace with dates, fees and statuses intact. From Excel, save the sheet
as CSV first. **Export…** (⇧⌘E) writes CSV, Excel-flavored CSV, JSON or
Markdown for all workspaces or one, optionally open requests only.

## Settings

| Pane | What it holds |
| --- | --- |
| General | Requester identity, the fee threshold letters quote ("contact me if fees exceed"), appearance, Software Update (check automatically or only when you choose Custodian → Check for Updates…, install automatically, Check Now) |
| Deadlines | Deadline notifications (due soon, due today, overdue) and Reschedule All Notifications |
| Statuses | Rename and recolor statuses, add your own, mark which count as open |
| Register | Register file, Hub folder, sync on launch, Sync Now, last sync |
| Storage & Sync | Attachment storage (copy in or reference in place), library location and size, Back Up Now…, Restore from Backup…, iCloud sync |
| Email | Which mail app composes messages |
| Security | Require Touch ID or your password to open Custodian; Lock Now |

**Backups** are one zip with the database, attachments and settings. A
restore is staged, applied on the next launch before the library opens,
and keeps the replaced data in a `PreRestore-<date>` folder.

**iCloud sync** is off by default; turn it on and relaunch to mirror the
library through your iCloud account.

## Apple Intelligence

On Macs with Apple Intelligence (macOS 26 or later), Custodian adds
on-device helpers marked with the sparkles symbol: **Autofill from
Description** in the request editor, **Draft Follow-Up** for unanswered
requests, **Refine** in the Generator, and **Suggest Mapping** on import.
They run on the Mac, cost nothing, and disappear on Macs without Apple
Intelligence. Review everything they write before sending.
