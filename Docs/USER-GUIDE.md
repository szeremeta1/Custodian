# Custodian User Guide

How to use each part of Custodian, from a first request to an appeal.
Screen names and menu items match the app as built from `main`. The images
come from the built-in demo library, so every agency and record in them is
invented.

- [The window](#the-window)
- [Setting up Custodian](#setting-up-custodian)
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
- [Letters](#letters)
- [Importing requests and documents](#importing-requests-and-documents)
- [Export](#export)
- [Proving what you have](#proving-what-you-have)
- [Settings](#settings)
- [Apple Intelligence](#apple-intelligence)

## The window

Custodian has one main window in three columns, like Mail:

1. **Sidebar.** Six sections at the top (Dashboard, All Requests,
   Documents, Reports, Agencies, Letters), then your smart lists and
   workspaces.
2. **Content column.** What the sidebar item lists: requests, document
   filters, agencies, templates, report kinds, and so on.
3. **Detail column.** The selected item. Requests also have an inspector
   on the right (View → Show Inspector, or the Inspector toolbar button).

Custodian reopens to the sidebar section and request you were last on.

## Setting up Custodian

![The Setup Assistant's first step](Screenshots/setup-welcome.png)

The first time Custodian opens on an empty library, the Setup Assistant
walks through seven short steps. Every step can be skipped, every choice
can be changed later, and each step says where its setting lives
afterwards. Quit halfway and it picks up at the same step next time.
Open it again any time from **Help → Setup Assistant…** or from the
empty request list.

1. **Welcome.** What Custodian does, in three lines. **Get Started** goes
   through the steps; **Explore with Sample Data** loads a few invented
   requests instead (see below).
2. **About You.** Your name and email for the letters Custodian drafts,
   and the law you usually file under. (Settings → Requester and
   Settings → Requests.)
3. **Storage.** Documents you add are copied into Custodian, and a
   backup is one file. (Settings → Storage and Settings → Backup.)
4. **Workspaces.** Rename the ones you have, or tick Personal, Work or
   Research to add them.
5. **Bring In What You Have.** The same choices as File → Import… (see
   [Importing requests and documents](#importing-requests-and-documents)),
   with a running count of what's in the library so far.
6. **Deadlines and Reminders.** Turn reminders on and choose how many
   business days ahead to warn. A worked example shows when a request
   filed today is due under your usual law, in business and calendar days.
   (Settings → Notifications.)
7. **Done.** What's in the library, and anything worth a look first:
   documents that need a request confirmed and requests already past due.

![Bring In What You Have](Screenshots/setup-bringin.png)

**Sample data.** Explore with Sample Data adds seven invented requests in
a "Sample Library" workspace, as one import. A banner at the foot of the
sidebar says sample data is showing; **Remove Sample Data** there (or
Revert in Import History) takes it all out again, and nothing you added
yourself is touched.

Custodian also sets up, on any first launch:

- the fifteen built-in statuses (Draft through Litigation),
- thirteen built-in templates: the standard OPRA request, the commercial-use and
  criminal-conviction certifications, an OPRA follow-up, the GRC denial of
  access complaint, the Special Service Charge challenge, and the standard
  FOIA request, FOIA administrative appeal, FOIA fee-waiver request and
  Still-Interested response, plus a request letter, a follow-up and an
  appeal of a denial that work under any law,
- a starter workspace, **Municipal Requests**.

## Keyboard shortcuts

These come from the app's menu commands (`Custodian/App/AppCommands.swift`
and the standard SwiftUI command groups it installs).

| Shortcut | Action | Menu |
| --- | --- | --- |
| ⌘N | New Request | File |
| ⌥⌘N | New Batch | File |
| ⇧⌘N | New Workspace | File |
| ⇧⌘I | Import… | File |
| — | Import History | File |
| ⇧⌘E | Export Requests… | File |
| ⌘P | Print… (the case file, letter, report or agency summary in front) | File |
| ⇧⌘P | Save as PDF… (the same pages as a PDF) | File |
| ⌘K | Search Everything… (command palette) | Edit |
| ⇧⌘D | Mark Submitted… | Request |
| ⇧⌘R | Record Response… | Request |
| ⌥⌘E | Grant Extension… | Request |
| — | Record Tolling… | Request |
| ⌥⌘P | Add Fee… | Request |
| — | Start Appeal… | Request |
| ⇧⌘U | Draft Follow-Up… | Request |
| — | Snooze Follow-Up ▸ 1 Day, 3 Days, 1 Week, 2 Weeks | Request |
| — | Email Custodian | Request |
| ⌥⌘G | Generate Letter | Request |
| — | Filing Helper… | Request |
| ⌘D | Duplicate | Request |
| ⌘1 | Dashboard | Go |
| ⌘2 | All Requests | Go |
| ⌘3 | Documents | Go |
| ⌘4 | Reports | Go |
| ⌘5 | Agencies | Go |
| ⌘6 | Letters | Go |
| — | Archive | Go |
| ⌃⌘A | Archive (or Unarchive) the selected requests | Request |
| ⌃⌘S | Show/Hide Sidebar | View |
| ⌃⌘I | Show/Hide Inspector | View |
| — | Assistant Activity | Window |
| — | Setup Assistant… | Help |
| ⌘, | Settings | Custodian |
| ⌘Z / ⇧⌘Z | Undo / Redo | Edit |

Request menu items act on the selected request and are dimmed when they
don't apply to it.

Inside the app:

| Key | Where | Action |
| --- | --- | --- |
| Delete | Request, agency, contact, template or form list | Delete the selected item (asks first) |
| Space | Documents | Quick Look the selected document |
| ↑ / ↓, Return | Command palette | Move through results, open the highlighted one |
| Return | Note field on a request | Add the note |
| Return / Esc | Sheets | Confirm / Cancel |

While the app is locked (Settings → Privacy & Security), every menu command is
disabled.

## Dashboard

![Dashboard](Screenshots/dashboard.png)

The dashboard is today's work: what needs you now, and nothing else.

- **Up Next** (content column): every running deadline in order, overdue
  first, with business-day countdowns, and appeal filing windows as
  calendar-day countdowns ("36 days to file").
- **Stat cards:** overdue (and how late the oldest is), due this week,
  follow-ups due, and open requests. Hover a card for what it counts.
- **Needs Attention:** overdue requests, most overdue first: past their
  due date with nothing sent by you since, or chased and still unanswered
  on the follow-up date.
- **Chased, Waiting:** requests past their due date that you chased
  after it, soonest follow-up first. They aren't counted as overdue;
  each shows "Chased, waiting to Dec 22" and returns to Needs Attention
  on that day if the agency hasn't answered.
- **Follow-Ups Due:** requests whose follow-up date has arrived, longest
  waiting first.
- **To Review:** imported documents still waiting in the review tray;
  click to see them in Documents.
- **Fees to Pay:** requests with a fee outstanding, largest first.
- **Recently Resolved:** what closed in the last 30 days.

A section appears only when it has something in it, and when nothing is
late, due for a follow-up, unpaid or waiting for review the dashboard says
**All Caught Up**. Trends and totals (monthly volume, outcomes, response
times, top agencies, exemptions and fees) are in **Reports → Statistics**;
the link at the bottom of the dashboard opens it.

## Requests

![All Requests](Screenshots/requests.png)

**All Requests** lists every request; a workspace in the sidebar lists only
its own. Each row shows the agency, the date, the status, your reference
number, a deadline badge (days left, due today, or days over), a
follow-up badge when one is due, and a paperclip count.

**Reference numbers.** Every request can carry your own number, such as
"R-042", separate from the confirmation number the agency gives you. Set
it in the New Request sheet, on the tracking card or in the inspector.
Each number can be used once (case doesn't matter), search finds it, and
Sort → Reference No. orders R-2 before R-10. Once your library uses
numbers, a new request is offered the next one.

Toolbar controls on the list:

- **Workspace** — switch between all requests and one workspace.
- **Sort** — Date Submitted, Due Date, Days Overdue, Agency, Status,
  Reference No., ascending or descending (remembered).
- **Search requests** field — matches titles, request text, agencies,
  reference and confirmation numbers, and tags.

### Filters and smart lists

The filter bar sits above the list. Click **Filter** to:

- **Show** All, Open, Due This Week, Overdue, Follow-Up Due, Drafts or
  Closed.
- **Add a filter**: Status, Agency, Law, Tag, County, Municipality, Date
  Filed, Has Fees, or Records Received. (Assigned To is offered when your
  library uses it.)

Each filter in use is a chip in the bar. Click a chip to change it, or
its ✕ to remove it. Status, Agency, Law and Tag take any number of
choices and match any of them; a request must pass every filter that is
set. Date Filed is a running range (Last 30 Days, This Year, …, which
moves with today) or two fixed days, both included. County and
Municipality match part of the name.

**Save** keeps the filters, with whatever is in the search field, as a
**smart list** in the sidebar. A smart list always shows the unarchived
requests that match now, across every workspace, with a count. Change
its filters and click **Save** again to update it (or Filter → Revert to
Saved). Right-click a smart list to rename or delete it; deleting one
removes only the saved filter, never a request. Smart lists are kept in
your settings and are included in backups.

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
anything is archived. The command palette still finds archived requests
(marked "Archived"), and the filter bar works inside Archive too. Open one and click **Unarchive** in the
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
   use without certification. Every other law has its own checks (a
   described record, overbreadth, date ranges, residency where only
   citizens may ask). FOIA requests add a fee category and an
   expedited-processing request.
2. **Generate** the letter (toolbar → Generate) and send it by **Email**
   (Apple Mail, Outlook or your default client), through the agency's
   **Portal** (the letter is copied for you and the portal opens), by fax,
   mail or in person. For FOIA.gov and portals that ask for each answer in
   its own box, **Filing Helper** lists every answer with a Copy button and
   opens the agency's FOIA.gov form, portal or a new email.
3. **Mark Submitted…** records the date, method and confirmation number.
   The deadline engine computes the statutory due date on the law's own
   holiday calendar: 7 business days for OPRA, 20 working days for FOIA,
   and each state's clock as listed in [JURISDICTIONS.md](JURISDICTIONS.md).
   Where a law sets no fixed deadline, the request shows none rather than
   a guess.
4. **Grant Extension…** records the new date, or one of the law's
   statutory tracks. For OPRA: 14 business days for a commercial or
   Daniel's Law request, or up to 21 business days from the notice for
   records in storage, with the date the custodian's notice arrived;
   notice after the original seven business days is flagged as
   deemed-denial evidence. FOIA offers the 10-working-day unusual
   circumstances extension. **Record Tolling…** (for laws that allow it,
   such as FOIA and Virginia) records that the agency stopped the clock,
   for example to ask you for information or to settle fees: the days left
   when it stopped run again from the day the agency received your
   answer.
5. **Record Response…** with an outcome: records provided, partial
   response (keeps the request open), no responsive records, or denied.
6. **Add Fee…** records estimates, charges, payments, refunds and waivers.
7. **Appeal…** (Request → Start Appeal…) appears once a request is resolved against you (see below).

Every step lands on the request's **timeline**, in date order even when you
log history after the fact. The detail also holds:

- **Tracking** — agency, channel, filing date, receipt number, statutory
  and agency-stated due dates, status, last reply and the follow-up date
  (snooze it or set a date by hand from the calendar menu on that row, or
  go back to the computed one).
- **Records Requested**, **Attachments** (drop files or click Add Files),
  **Correspondence** (drag `.eml` messages from Mail or Outlook), **Notes**,
  **Fees** and **Exemptions Cited**.

The **inspector** edits the workspace, agency and venue, submission method
and confirmation number, a manual deadline override (which wins over
extension and statutory dates), assignee, reference URL, commercial use,
records received, tags, FOIA fee category and expedited flag, and the
governing law. Once a request is filed it also has:

- **Correct Filed Date…** for a filing date entered wrong. The statutory
  due date is worked out again; the status stays as it is.
- **Set Received Date…** for when the agency got the request later than
  you sent it (a letter in the mail). Under laws that count from receipt,
  the deadline runs from this date. **Clear Received Date** goes back to
  the filed date.
- **Stop Clock…** and **Restart Clock…** for when the deadline is
  suspended, for example while the custodian waits for you to clarify
  (under OPRA, as in *Moore v. Old Bridge*). No deadline runs or reminds
  while it's stopped; when it restarts, the business days it was stopped
  move the due date out by as much.
- **Record Reply…** for an interim reply that isn't the answer: an
  acknowledgement, fee notice, clarification request or extension notice.
  It sets the last reply date, and an acknowledgement marks the request
  acknowledged.

When incoming mail or a scanned letter asks whether you are "still
interested", demands you narrow the request, or threatens to close it,
Custodian logs a flagged timeline event, notifies you, and the
Still-Interested Response template is ready to answer it.

### Reading a reply

Drop an agency's reply on a request (a PDF, a scan, an email saved as
.eml, a text file), or add it with **Add Files**. It is filed exactly
as before. Custodian then reads it, on this Mac, and when the reply
says something the request doesn't record yet, a banner at the top of
the request says so: "“Denial letter.pdf” suggests 3 updates".

**Review…** opens the list. Each line is one change, with the words in
the reply it came from:

- **Mark acknowledged**, on the day of the reply.
- **Record an extension** to the date the letter names. When the letter
  invokes one of the law's own extensions ("unusual circumstances") or
  gives only a number of days, the deadline engine works the date out,
  holidays included.
- **Note the agency's own date**, when it says when it expects to
  answer. It sits beside the statutory due date and never replaces it.
- **Add a fee**, charged or estimated.
- **Record an exemption** the letter cites, from the law's catalog.
- **Record pages** released in full, released in part and withheld.
- **Record the response**: records provided, partial, no responsive
  records or denied.

Nothing is switched on to begin with, and nothing changes until you
press **Apply**. Switch on what is right; a date, an amount, the page
counts or the outcome can be corrected first, and so can the day the
reply is dated. Each change you apply is made the same way its own
sheet would make it, lands on the timeline naming the document it came
from, and can be undone one step at a time with ⌘Z. **Dismiss** sets
the suggestions aside; the reply stays filed.

To read a document that is already filed, right-click it under
Attachments or Correspondence and choose **Read for Updates…**. Records
the agency released, and anything that proposes nothing, raise no
banner. The reading is pattern matching, not judgment: it can miss a
date written an unusual way or misread a scan, which is why you
confirm every line.

### Linked requests

A follow-up, a resubmission, a narrowed version, an appeal and the same
request sent twice are one matter in several requests. **Request → Link
to Request…** (or **Link Request** in the request's Linked Requests
section) ties the request you're on to the one it builds on, with a kind
and an optional note. Each request then shows the other, worded from its
own side ("Follow-up of" on one, "Followed up by" on the other); click
it to open it. Two requests carry one link. Removing a link changes
neither request, and deleting a request removes only its links.

### One request, many agencies (batches)

When the same request goes to a dozen towns, write it once.
**File → New Batch…** (⌥⌘N) asks for a name, the records you want, a
workspace and the agencies, picked from a searchable list. Creating it
makes one draft request per agency. Each is an ordinary request under
that agency's own law, with its own reference number, so a batch can mix
OPRA towns with a federal agency and every deadline is still right.

The batch appears under **Batches** in the sidebar. Select it to see its
requests in the list and, while none is selected, the batch's page:

- A progress bar and totals: how many are filed, answered and overdue,
  pages released and withheld, fees charged and still owed.
- A grid with one line per agency: reference number, law, where it
  stands, filed, due and answered dates, pages and fees. Click a column
  to sort; double-click a line to open that request.
- **Mark Batch Submitted** files every request that hasn't been filed,
  on the date you choose. Each gets its own due date under its own law,
  and the sheet shows them before you confirm. Requests already filed
  are left alone.
- **Add Agencies** drafts the same request for more agencies.
- The **⋯** menu saves a letter for every agency as PDFs into a folder
  (each from the template that fits that request's law), exports the
  grid as a CSV, and renames or removes the batch.

Requests you already have can be grouped too: right-click one or more
in the list and choose **Add to Batch**, or drag them onto a batch in
the sidebar. Removing a batch only ungroups its requests; nothing is
deleted. Each step is one Undo.

### The release ledger

**Request → Record Release…** records what a response actually gave
you: pages released in full, pages released in part (redacted) and
pages withheld, with the day it arrived. A request can have several
releases; the Releases section totals them and shows the share
withheld, and each release is noted on the timeline.

### Logging a call

**Request → Log Contact…** (⇧⌘L, also **Log Contact** above the
timeline) records a phone call, a portal message or a conversation in
person: who it was with, what was said and what the agency promised.
It becomes a timeline entry, sealed like the rest, so "the clerk said
Friday" has a dated record. A contact logged after the due date counts
as a chase (see below).

### Logging a follow-up

**Request → Log Follow-Up…** (also **Log Follow-Up** above the
timeline) records a follow-up you sent the agency: how it went (email,
portal, phone, letter, a request for mediation), what it asked and when
to follow up again, five business days later unless you change it (a
final notice that gives the agency ten working days, say). An email you
sent and filed on the request counts as a follow-up on its own, and so
do a logged contact and an appeal.

A request past its due date that you chased after that date is **Chased,
Waiting**: not overdue, and not in the Overdue count, until its next
follow-up date. If the agency hasn't answered by then it is overdue
again and its follow-up is due. A chase on the due date itself doesn't
count: the agency still had the rest of that day.

### Follow-ups and snooze

Every open request has a follow-up date: the business day after its
due date, or twenty weekdays after the last contact when no statute sets
a clock, or five business days after a follow-up you sent after the due
date. The agency has until the end of the due date, so a request is
never overdue, and never due a follow-up, on the due date itself. When
the agency gives a later date than the law's (a receipt that says "due
December 3"), that date is the due date. When it arrives the
request shows a **Follow up** badge, joins the **Follow-Up Due** filter
and, at 9 AM, sends a notification.

Once you've chased the agency, **Snooze Follow-Up** puts the request away
for 1 day, 3 days, 1 week or 2 weeks. It leaves the badge, the filter and
the counts until then, and reminds you again that morning. You can snooze
from:

- the notification (Snooze 1 Day, Snooze 1 Week);
- **Request → Snooze Follow-Up**;
- the right-click menu in the request list, on one request or a
  selection;
- the calendar menu on the Tracking card's Follow up row;
- the menu bar item.

A snooze that would end on a weekend or a holiday ends the next business
day. Each snooze is logged on the timeline and can be undone. Snoozing
only moves the follow-up date: the response deadline is untouched, and an
overdue request stays overdue until you log the follow-up you sent. For a
date further out, use **Set Follow-Up Date…** on the Tracking card.

A request under no statute (Other or No Statute), or under a law with no
fixed response period, has **No legal deadline**: it is never overdue,
and a date the agency gave it is followed up, not counted against it.

### The Dock badge and the menu bar

While Custodian is open, its Dock icon carries the number of overdue
requests: the same number as the dashboard's Overdue tile. Settings →
Notifications → Dock Icon can make it count follow-ups due instead (a
number you can work down to zero by snoozing or hearing back), or turn it
off.

The Custodian item in the menu bar lists what is overdue, due this week
and ready for a follow-up, six of each with Show All for the rest. Click
a request to open it; a follow-up opens a submenu with Open Request and
the snoozes. Nothing is listed while Custodian is locked. Turn the item
off in Settings → General, or drag it out of the menu bar with ⌘.

## Appeals and the exemption ledger

Record each exemption the agency cites under **Exemptions Cited**: OPRA
categories and FOIA (b)(1)–(b)(9) come from a catalog, anything else with
**Other…**. Then **Appeal…** opens an appeal in one of the law's venues:

| Law | Venue | Filing window |
| --- | --- | --- |
| OPRA | Government Records Council | 45 calendar days from the denial |
| OPRA | Superior Court of New Jersey | 45 calendar days from the denial |
| FOIA | Agency administrative appeal | 90 calendar days from the letter (the agency's own rule, when the directory has it, is shown too) |
| FOIA | OGIS mediation | none fixed |
| FOIA | Federal district court | none fixed |

Every state law lists its own venues and windows the same way; its
research brief in [Jurisdictions](Jurisdictions) gives the sources.
Appeals already started keep the deadline they were given.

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
file from Custodian. Emails stay in their request's Correspondence, except
imported mail not yet filed on a request, which waits in the Inbox. See
[The review tray](#the-review-tray).

Text in PDFs is read from their text layer; scans and images go through
on-device text recognition (Vision). Either way the text feeds search.

### Redactions that didn't redact

Agencies sometimes "redact" a PDF by drawing a black box over the words,
or highlighting them in black, and send the file with the words still in
it: select the text in Preview and it can be copied. Custodian checks
every PDF for this when you attach or import it (and once for the PDFs
already in your library). A PDF with text under a cover gets an orange
**Hidden text** flag on its row in the request and under its thumbnail in
Documents. Click the flag to see which pages and how many covered areas.
In Documents, **Show → Hidden Text** lists only these files.

Custodian flags; it doesn't reveal. It never shows the covered text and
never changes the file. What you do next is yours to decide: check the
pages before you share or publish the PDF.

The check looks for boxes, white-out, opaque shapes, black highlights and
redaction marks that were never applied. Text hidden under a pasted image
or an irregular shape isn't detected, so a PDF without the flag isn't
proven safe. To look again, right-click the document and choose **Check
Redactions Again**.

### Acrobat PDF portfolios

Some agencies send a "PDF portfolio": a file whose only page says *For
the best experience, open this PDF portfolio in Acrobat X…*, with the real
documents hidden inside. Custodian unpacks these when you attach or import
them. The document becomes one ordinary PDF of everything inside, in the
portfolio's order, with a bookmark for each document (open the sidebar in
Preview to jump between them). Files inside that aren't documents, such as
spreadsheets, are added to the same request as files of their own. The
original portfolio is kept: right-click the document and choose **Show
Original Portfolio in Finder**.

Portfolios filed before Custodian could do this show a banner at the top
of Documents. Click **Unpack…** to convert them all; the originals are
kept the same way.

## Search and the command palette

⌘K opens the palette from anywhere: type, use ↑/↓, press Return. It
covers requests, agencies, contacts, attachments (including recognized
text), emails, notes and templates, and lists a few of each kind so
documents and emails aren't crowded out by requests.

To narrow requests by status, agency, law, tag, place, date filed, fees
or records received, use the filter bar above the request list (see
[Filters and smart lists](#filters-and-smart-lists)). There is no longer
a separate Search section.

## Reports

The Reports section lists **Statistics** first, then **My Reports** (the
reports you've saved), then the library, grouped: Overview, Deadlines &
Compliance, Agencies, Outcomes, Fees, Appeals & Exemptions, Activity &
Workload, and Chronologies & Evidence. Type in the search field above
the list to find a report by name or description.

**Statistics** shows the headline figures (open, overdue, due this week,
deadlines kept, median days to first response and to completion,
records released, appeals won, fees paid, documents) and charts of
requests filed and resolved by month, the backlog, outcomes, deadline
results overall and by law, time to first response, overdue aging, an
agency scorecard, fees by month, exemptions claimed and how requests
were sent. Pick a workspace, a law and a period in the toolbar. Click a
figure or a chart's arrow to open the report behind it.

**A report** shows its chart (for grouped reports), its table and its
totals. Click a column header to sort. Double-click a row to open the
request, or, for a group, to see the requests in it. **Notes** under the
table say exactly how the figures are counted. The toolbar picks the
workspace and period, **Export** saves CSV or PDF or
prints (with your Printing settings), and **Edit Report** opens the builder:

- **Kind:** a list of requests (one row each), a grouped summary (one
  row per value of any of 20 dimensions: agency, workspace, law,
  jurisdiction, status, outcome, deadline result, overdue age, response
  time, month, quarter or year filed, month resolved, how it was sent,
  county, municipality, tag, appeal venue, appeal outcome or exemption,
  with any of 43 figures you choose), or a chronology (every dated
  milestone, letter, fee and appeal step, oldest first, ready for a
  complaint or an appeal).
- **Columns or figures**, in the order you drag them.
- **Order:** sort by any column, and show only the top 5 to 100.
- **Chart** (grouped reports): bars, columns, a line or a donut, of the
  figure you pick. Bars show the first 12 rows in the table's order
  (the table always has them all), a donut sums its smallest slices
  into "Other", and a group with nothing to measure (a dash in the
  table) is left out of the chart rather than drawn as zero.
- **Which requests:** filed, open, resolved or drafts; a period by
  filed, resolved, due or created date (or custom dates); workspaces,
  laws, agencies, statuses, outcomes and tags; only overdue, missed
  deadlines, follow-ups due, with fees or appealed; and archived
  requests, which are otherwise left out.

Changes apply at once. **Save as My Report…** keeps a library report
with your changes; a saved report has **Save Changes**, **Save As New
Report…** and **Revert to Saved**. **New Report** (+) starts one from
scratch. Right-click a report to duplicate or delete it. Saved reports
are kept with your settings and carried in backups.

Overdue, on time and late are worked out by the same deadline rules as
the Dashboard and the request badges, counting business days on each
request's own holiday calendar.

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
request automatically. **Add Federal Agencies…** browses a bundled directory
of 409 federal FOIA offices built from FOIA.gov's agency list: intake email,
mail address, portal or FOIA.gov form, public liaison, median processing
days and, for most, the agency's own appeal window and appeal address.
Search by name or department; nothing is added until you choose.
**Settings → Agencies → Refresh from FOIA.gov** downloads the current list
when you press it (the only time Custodian goes online for it); add your
own free api.data.gov key there if the shared demo key is busy.

**Closed Days** on an agency's page lists days its offices are shut that
its law's holiday calendar doesn't know: a town hall closed the day
before Christmas, a county holiday, a snow day the clerk mentions. Write
one per line, like `2026-12-24 Christmas Eve`. Those days stop counting
as business days for that agency's requests, and the due dates of its
open requests are counted again (each says so on its timeline).

An agency's page lists its **Contacts**: the people there (clerks,
liaisons, lawyers), each with a role, email, phone and notes. **New
Contact** adds one; click a contact for its details, use the envelope to
email them, and right-click to delete. Typing a person's name in the
agency list's filter finds their agency, and ⌘K finds the person. A
contact can also be tied to a workspace. Contacts that belong to no
agency wait at the top of the agency list ("2 contacts have no agency");
open them there, or pick an agency for each.

An agency's page also keeps its **Official Forms**: its own request form
and anything else it makes you fill in. **Add Form…** stores the file
once; Quick Look previews it, and the ⋯ menu opens it, renames it or
moves it to another agency (**Form Details…**) or deletes it. Forms
added before forms lived on agencies went to the agency in their
municipality; any that couldn't be matched wait at the top of the
agency list ("2 forms have no agency") until you pick an agency for
each.

Once you've filed with an agency, its page opens with its **Track
Record**: the median days to its first real answer, the share of
deadlines it kept, the share of decided requests it denied, the typical
fee (the median it charged, across requests it charged for) and the
exemptions it cites most. Under each figure is how many requests it
rests on, so you can tell a pattern from a single case. These are the
same figures Statistics and the By Agency reports print; archived
requests aren't counted. When you pick the agency on a new request, the
editor says the same in a line ("Usually answers in 31 days, on time 60%
of the time (12 requests answered).").

## Letters

**Letters** lists your templates on the left, grouped by kind (request
letters, certifications, follow-ups, appeals, other), and shows the
selected one on the right. The **Letter | Template** control in the
toolbar chooses what you see:

- **Letter** fills the template with the request, agency and your
  requester details, shows a live preview, lists any placeholders it could
  not fill, and can export a PDF, start an email, copy the text, or **File
  on Request** to keep the letter with the request. **Generate Letter**
  (⌥⌘G) on a request opens here, on the request letter for that
  request's law.
- **Template** edits the wording behind it: name, summary, kind, agency
  and the body with its `{{TOKEN}}` placeholders (the editor lists the
  ones in use).

Built-in templates are marked and can be duplicated; **+** starts a new
one of your own.

Ten built-in templates are written for OPRA or FOIA. Three are marked
**(Any Law)**: a request letter, a follow-up and an appeal of a denial.
They name no statute themselves. Letters fills these placeholders
from the request's law, so the same letter is right in every state:

| Placeholder | Filled with | Pennsylvania example |
| --- | --- | --- |
| `{{LAW_NAME}}` | The statute's full name | Pennsylvania Right-to-Know Law |
| `{{LAW_CITATION}}` | Its citation | 65 P.S. § 67.101 et seq. |
| `{{LAW_SHORT_NAME}}` | Its short name | RTKL |
| `{{REQUEST_NOUN}}` | What the law calls a request | Right-to-Know Request |
| `{{CUSTODIAN_TITLE}}` | The official a request goes to | Agency Open Records Officer |
| `{{DENIAL_TERM}}` | What the law calls a refusal | Denial |
| `{{RESPONSE_DEADLINE_SENTENCE}}` | The closing line of a request | I look forward to your response within the 5 business days the law allows. |
| `{{RESPONSE_PERIOD_SENTENCE}}` | How long the law allows, for a follow-up | The Pennsylvania Right-to-Know Law allows 5 business days for a response. |
| `{{APPEAL_VENUE}}` | The review an appeal asks for | Office of Open Records |

Where a law sets no fixed number of days (Ohio, Florida, Wisconsin and
others), the two sentences say so and name no deadline. You can use these
placeholders in your own templates too.

A request under OPRA or FOIA still starts from the letter written for that
law. A request under any other law starts from the any-law letter, unless
you have written your own template for that law or for the agency, which
comes first. On a denied request, **Draft Appeal** is offered for a review
made by letter (an agency head, an attorney general, an ombudsman, a
records council) and not for a court, where the filing is a pleading. The
appeal letter leaves the reviewing office's address and your argument for
you to fill in, in square brackets.

## Importing requests and documents

Bring in requests you already track and the letters, records and email
that came back. Start an import from:

- **File → Import…** (⇧⌘I), or the Import button in the request list
  and Documents toolbars;
- dropping files or folders on the window or on Custodian's Dock icon;
- **Open With → Custodian** in the Finder;
- the Shortcuts action **Import into Custodian**, which imports without
  asking anything (as if you accepted every suggestion) and leaves
  anything it can't place in the Inbox.

![Choosing what to import](Screenshots/import-choose.png)

Nothing is written until the last button. Every import is one step you
can undo with Edit → Undo, and one entry in **File → Import History**,
where **Revert** takes it back later: what it added is removed, and fields
it filled in on existing requests go back to how they were.

### Requests from a spreadsheet

Custodian reads CSV and TSV, Excel (.xlsx), JSON, and tables pasted from
Numbers, Excel or Google Sheets. From Numbers, choose File → Export To →
CSV.

1. **Columns.** Custodian recognises the usual headings, in many
   spellings ("Sent to", "Date sent", "Tracking #", "Case No.") and shows
   the first rows as they'll be stored. Change any column. When a heading
   isn't recognised, Apple Intelligence can suggest where it goes
   (**Suggest Columns**). Your choices are remembered for the next sheet
   with the same headings.

   ![Columns](Screenshots/import-columns.png)

2. **Values.** The workspace the requests go into; a table of each status
   wording in the sheet ("awaiting response", "closed – records received")
   and the Custodian status it becomes; and each agency name, matched to
   an agency you already have where it's the same one under another
   spelling ("Twp. of Example" and "Township of Example", "NJDOT" and "NJ
   Department of Transportation"). Close but uncertain matches are marked
   **Similar** and kept as new agencies until you say otherwise.

   ![Values](Screenshots/import-values.png)

3. **Review.** How many requests will be added, updated, skipped, and
   need you to decide. A row is the same request when it has the same
   unique ID, the same confirmation number at the same agency, or the same
   title, agency and filed date; Custodian then only fills in fields that
   are empty, and skips the row if there's nothing to fill. A row that only
   **looks similar** (same agency, a title at least 75% alike, filed
   within a week) is never guessed: choose Add, Skip or Update for it.
   Rows repeated within the sheet are skipped.

   ![Review](Screenshots/import-review.png)

Due dates are worked out from the filed date and the law, the same way as
for a request you add by hand. If the sheet gives a due date, Custodian
keeps it as given.

### Documents and email

Choose files, folders or zip archives, or saved mail (.eml from any mail
app, .emlx from Apple Mail). Attachments inside an email are imported too.
Outlook's .msg format isn't read; save those messages as .eml first.
Custodian reads every file, without changing it, and decides which request
each belongs to, strongest evidence first:

1. a folder named for the request's confirmation number or title, or for
   an agency with only one request;
2. the request's confirmation, case or tracking number in the file name,
   the email subject, or the text;
3. an email that replies to one already filed on a request;
4. the agency's name in the text, with a date while the request was open.

![Documents to file](Screenshots/import-documents.png)

Strong evidence files the document. Weaker evidence files it but marks it
**Needs Review**. With no good match it goes to the **Inbox**. Each row says
why. Change any row's request, send it to the Inbox, or skip it.
Custodian also says what each document looks like (an acknowledgment, a
fee letter or invoice, a denial, records), and may suggest a change to its
request, such as moving it to Acknowledged or recording a $12.50 fee. A
suggestion is applied only when you tick it.

Options on the same screen:

- **Read scanned pages and photos.** Recognises text in scans and images on this Mac,
  so they can be matched too. Slower; on by default.
- **Copy into Custodian** or **Link where they are**, as in Settings.
  Files that came out of a zip or an email are always copied.

The same file is never imported twice: a file whose contents are already
in Custodian is listed as a duplicate and skipped. Files keep their
original names. A file that can't be read is listed with the reason, and
the rest go ahead.

Large folders import in the background with a progress bar and a Stop
button. Stopping keeps what's already filed. If Custodian quits
mid-import, it offers to carry on next time, and picks up where it left
off.

![Finished](Screenshots/import-filed.png)

### The review tray

In **Documents**, the **Show** menu picks All, **Needs Review**, **Inbox**
or **Imported Today**. Right-click a document to **Confirm Request**,
**Move to Another Request…** (or **File on Request…** for one in the
Inbox), **New Request from Document**, or **Move to Inbox**. An email filed from the Inbox joins its
request's Correspondence.

Imported text is treated as data, never as instructions. Custodian only
reads the files you choose, and nothing leaves your Mac.

## Export

**Export Requests…** (⇧⌘E) writes CSV or JSON for all workspaces or one, optionally open requests
only. The CSV opens in Excel and Numbers, and imports back cleanly,
including each request's page totals from the release ledger and its
links to other requests.

## Proving what you have

Custodian keeps the means to show that a record is what the agency sent
and that your log of the request wasn't rewritten afterwards.

- **Fingerprints.** Every document and saved email gets a SHA-256
  fingerprint the moment it is filed. Right-click a document → **Copy
  SHA-256 Fingerprint** to quote it.
- **A sealed timeline.** Each timeline entry is sealed as it is written,
  with a hash of the entry and of the seal before it. Change an entry
  behind Custodian's back and its seal no longer matches; remove one and
  its number is missing. Entries that were already in your library when
  sealing arrived are sealed too, and marked as sealed after the fact.
- **Verify Integrity.** Request → **Verify Integrity…** checks one
  request; File → **Verify Library Integrity…** checks everything. It
  hashes every file again, checks every seal, and lists what changed,
  went missing or was removed. Removing a timeline entry yourself shows
  up as a removal, not as a fault. Nothing is ever repaired or deleted.
  For one request it also shows the **timeline seal**: one value that
  stands for the whole timeline as of now. Keep a copy somewhere else
  (an email to yourself or your editor will do) and you can show later
  that nothing before that day was changed.
- **Evidence packages.** Request → **Export Evidence Package…** writes a
  zip for an editor, a lawyer or the GRC: the files byte for byte, the
  request, the timeline with its seals, a manifest saying which files
  still match their fingerprints, and a `SHA256SUMS` anyone can check in
  Terminal with no Custodian. The package's own fingerprint is shown and
  noted on the timeline; send it separately from the package. Add a
  passphrase and the package is encrypted (`.custodianevidence`); File →
  **Open Encrypted Package…** opens one.
- **Appeal packets.** Request → **Export Appeal Packet…** (or **Export
  Packet…** on the appeal card) writes the record an appeal attaches as
  one PDF: a summary in the venue's own words (a GRC complaint names a
  Complainant and a Custodian of Record, a FOIA appeal a Requester and
  an Agency), the request, the chronology, the exemptions claimed and
  pages released, an exhibit index with page numbers, then each exhibit
  behind a cover page, oldest first. Pick the venue and tick the
  exhibits; records the agency released start unticked. PDFs go in page
  for page, untouched and still searchable; images, saved emails and
  text files are set on pages; anything else (a spreadsheet, a
  recording) is listed in the index with its fingerprint, to send
  beside the packet. The index says which exhibits still match the
  fingerprint taken when they were filed, the PDF has a bookmark for
  every section and exhibit, and the file's own fingerprint is noted on
  the timeline. The packet is the record, not the argument: the
  complaint or appeal letter itself is still yours to write, from a
  template or by hand.
- **Copies without metadata.** Right-click a PDF or image → **Save a
  Copy Without Metadata…** before you send a file on. The copy has no
  author, software, GPS or device details. Your original is untouched.
  It can't remove anything visible on the page.

The seals show a change; they can't stop a determined person with
access to your Mac from rewriting all of them. The copy of the timeline
seal you keep elsewhere is what settles that.

## Printing

Everything Custodian prints goes through one print engine, so a letter, a
case file and a report share your letterhead, markings and page numbers,
and "Save as PDF" is the same pages as the printout.

**What you can print**

- **A letter** (Letters → Print, or ⌘P there): your request or appeal
  letter on your letterhead, ready to sign.
- **A case file** (Request → Print Case File…, the Print button on a
  request, or ⌘P): summary, deadlines, timeline, correspondence,
  documents, fees, exemptions and appeals.
- **A document index** (Request → Print Document Index…): every filed
  document with its type, date, size and SHA-256 fingerprint, for the front
  of an evidence package or appeal.
- **A fax or certified-mail cover sheet** (Request → Print Fax or Mail
  Cover Sheet…): who it goes to and from, the date, the page count, a
  tracking number and a message.
- **An agency summary** (Agencies → Print): contact details, track record
  and requests.
- **A report** (Reports → Export → Print…).
- **A filed document with page stamps** (right-click a document → Print
  with Page Stamps…): a copy with your header, footer, banner, watermark
  and a Bates-style page ID on every page. PDFs, images, text and saved
  mail work; the filed original is never changed.

The print panel has a live preview, and a **Custodian** section with the
options people change most (confidentiality, watermark, page IDs, page
numbers, date stamp, paper, letterhead, and for a case file the sections
and private notes). Those apply to that print only. **⇧⌘P** (Save as PDF…)
writes the same pages to a file.

**Settings → Printing** sets the defaults, beside a preview page that
changes as you do:

| Section | What you set |
| --- | --- |
| Letterhead | A logo (any image; it is scaled down and kept in your settings), its side and size, and the sender block: your Requester details, or others typed here. Nothing prints until you fill them in. |
| Header and Footer | Text for each, with `{{TITLE}}`, `{{REFERENCE}}`, `{{AGENCY}}`, `{{NAME}}`, `{{DATE}}`, `{{PAGE}}` and `{{PAGES}}`; "Page X of Y" or "Page X"; a date stamp. |
| Confidentiality | None, Confidential, Privileged & Confidential, Attorney Work Product, or your own words; at the top, bottom or both. |
| Watermark | Text (DRAFT, COPY, your own), opacity and angle. |
| Page IDs (Bates) | A prefix, a start number and digits ("REQ-000001"), at the bottom right of every page; optionally the next printout continues the numbering. |
| Page | US Letter or A4, margins, font and size. |
| Case File Contents | Which sections print. Your notes, the text of emails and tags are off until you turn them on; private notes can be withheld. |

A banner is a marking, not legal advice.

## Settings

Settings (⌘,) is laid out like System Settings: panes in a sidebar on the
left, with a search field above them. Type what you're looking for
("restore", "touch id", "dark") and the sidebar narrows to the panes that
have it.

| Pane | What it holds |
| --- | --- |
| General | Appearance, which mail app composes messages, whether Custodian shows in the menu bar, Software Update (check automatically or only when you choose Custodian → Check for Updates…, install automatically, Check Now) |
| Requester | Your name, address, email and phone for letters and forms; **Other addresses that are mine** (mail sent from any of them is filed as sent by you, matched as whole addresses) with **Recheck Saved Mail…** to correct mail already saved; and the fee threshold letters quote ("contact me if fees exceed") |
| Printing | Letterhead and logo, header and footer, page numbers, date stamp, confidentiality banner, watermark, page IDs, paper, margins, font and case-file contents, with a live preview (see **Printing**) |
| Requests | The law new requests usually use, with a worked example of its deadline, and **Edit Statuses…**: rename and recolor statuses, add your own, mark which count as open |
| Notifications | Deadline notifications (due soon, due today, overdue) and follow-up reminders, what the Dock icon's badge counts, a warning with a button when macOS isn't letting Custodian show notifications, and Reschedule All Notifications |
| Agencies | Refresh the federal directory from FOIA.gov, go back to the bundled one, and an optional api.data.gov key |
| Storage | How added files are kept: copied into Custodian, or (under Advanced) linked where they are; and the size and location of the attachment library and the database |
| Backup | When you last backed up, Back Up Now…, Restore from Backup…, and Encrypt backups with a passphrase |
| Assistants | Let AI assistants such as Claude read Custodian, and optionally record changes; which workspaces they see; setup for each assistant (see [ASSISTANTS.md](ASSISTANTS.md)) |
| Privacy & Security | Require Touch ID or your password to open Custodian; lock when the Mac sleeps or its screen locks, and after an idle period you choose; Lock Now |

**Backups** are one zip with the database, attachments and settings
(everything except assistant access, which a restore never turns on). The
Backup pane says so when you've never backed up or the last one is a month
old. A restore is staged, applied on the next launch before the library opens,
and keeps the replaced data in a `PreRestore-<date>` folder.

With **Encrypt backups with a passphrase** on, Custodian asks for a
passphrase each time you back up and writes a `.custodianbackup` file
nobody can open without it. Custodian never stores the passphrase, and
there is no way to recover a backup whose passphrase is lost.

Your library stays on this Mac; it doesn't sync through iCloud. Each time
Custodian opens it keeps a copy of the database, the newest seven, in a
`Safety Copies` folder beside it. If the library ever fails to open,
Custodian keeps a copy of it as it was, says so, and offers **Restore from
Backup…**; it never starts you on an empty library silently.

## Apple Intelligence

On Macs with Apple Intelligence (macOS 26 or later), Custodian adds
on-device helpers marked with the sparkles symbol: **Autofill from
Description** in the request editor, **Draft Follow-Up** for unanswered
requests, **Refine** in Letters, and **Suggest Columns** on import.
They run on the Mac, cost nothing, and disappear on Macs without Apple
Intelligence. Review everything they write before sending.

## AI assistants

Assistants that support MCP (Claude Desktop, Claude Code, Codex and
others) can read your requests and, if you allow it, do what you can do
in the app: record responses and replies, fees, notes, appeals and status
changes, attach, rename, move and remove documents (up to 200 MB each),
correct dates, stop the clock, and keep agencies, templates and settings.
It's off until you turn it on in Settings → Assistants, and read-only
until you choose otherwise. Every call shows in **Window → Assistant
Activity**, where any change can be undone, even after later changes.
Assistants never send email, pay fees, delete requests or workspaces, or
touch backups and security settings. See [ASSISTANTS.md](ASSISTANTS.md)
and the full list in [MCP-PARITY.md](MCP-PARITY.md).
