# Changelog

All notable changes to Custodian. Release notes for each published version
are in [Docs/releases](Docs/releases). Dates are commit dates.

## 1.5 (build 14) — 2026-12-16

### Changed

- **Overdue means it's your move.** A request counts as overdue (the
  Overdue tile, Needs Attention, the Overdue filter, the Dock badge, the
  menu bar and `get_dashboard`) only while the agency is past its due
  date and nothing has gone out from you since, or once the follow-up
  date you were waiting for has come with no answer. A request you chased
  after its due date (an email you sent, a logged follow-up or contact,
  an appeal or a request for mediation) moves to **Chased, Waiting**: its
  badge reads "Chased, waiting to Dec 22" and the Dashboard lists it in
  its own section, not in the Overdue count. It comes back to Overdue on
  its follow-up date if the agency hasn't answered. Reports and agency
  scorecards still count it as late, because legally it is.
- **A chase sets the next follow-up date.** After the due date, a
  follow-up you send gives the agency a working week (five business days)
  to answer before the follow-up date comes round again, unless you set
  another date. A follow-up date set by hand that a later chase has acted
  on gives way to the chase's own date, so a stale date can't hold a
  request in Overdue.
- **No legal deadline.** A request under no statute (Other or No Statute)
  or under a law with no fixed response period never computes an
  overdue: a date the agency gave it is an estimate to follow up on. Its
  badge says "No legal deadline" (with the follow-up date when you set
  one), it stays out of Up Next and Due This Week, and it never sends an
  overdue alert. Assistants see the state as `no_legal_deadline`.

### Added

- **Log Follow-Up…** (Request menu, and **Log Follow-Up** above the
  timeline) records a follow-up you sent (email, portal, phone, letter,
  mediation request), what it asked, and when to follow up again
  (default: five business days later). The assistant tool
  `log_follow_up` does the same; `file_correspondence` of an email you
  sent counts as a follow-up by itself.
- Assistants: `get_request` and every request summary give the deadline
  state `chased_waiting` with `last_follow_up` and `waiting_until`, and
  a separate `overdue` flag beside `past_due` (the legal fact);
  `get_dashboard` adds `chased_waiting_count` and `chased_waiting`.
- **Printing that works, everywhere it matters.** One print engine now
  makes every printout and PDF: the system print panel with a live preview
  and a Custodian options pane (confidentiality, watermark, page IDs,
  paper, sections, letterhead) that changes this print only, and Save as
  PDF from the same pages. It prints a **letter** from Letters (Print and
  Export PDF), a request's **case file** (summary, deadlines, timeline,
  correspondence, documents, fees, exemptions, appeals), a **document
  index** with SHA-256 fingerprints, a **fax or certified-mail cover
  sheet**, an **agency summary**, every **report**, and any filed document
  **with page stamps** and Bates-style page IDs (a copy; the original never
  changes). File → Print… (⌘P) and Save as PDF… (⇧⌘P) act on what is in
  front; Request has Print Case File…, Print Document Index… and Print Fax
  or Mail Cover Sheet….
- **Settings → Printing**, with a live preview page: letterhead with your
  logo (from Requester details or its own), header and footer text with
  {{tokens}}, "Page X of Y", a date stamp, a confidentiality banner
  (Confidential, Privileged & Confidential, Attorney Work Product or your
  own words), a diagonal watermark with its text, opacity and angle, page
  IDs with a prefix and start number, US Letter or A4, margins, font, and
  which sections of a case file print. Your notes and tags stay off a
  printed case file unless you turn them on, and private notes can be
  withheld ("[Private note withheld]").

### Fixed

- **The Print button did nothing in the shipped app.** Reports → Export →
  Print… built a print panel, but the sandboxed app had no printing
  entitlement, so macOS gave it no printers to print to. The entitlement
  is now on, and File → Print… (⌘P), which no screen answered, is wired.
- Report PDFs follow the paper and margins in Settings → Printing, and
  carry its page numbers instead of a fixed "Custodian / Page X of Y".
- **Report PDFs and printouts showed only their first column.** Reports →
  Outcomes printed just the Outcome column (no counts or median days),
  and Request Register, By Workspace, By Law and most grouped or wide
  reports lost columns the same way. Every column now gets room sized to
  its text, and wide reports set their cells on two lines rather than
  cutting them off.
- A printed case file's Deadlines section says where the request stands:
  overdue, chased and waiting until the follow-up date, or no legal
  deadline (and then no due date). The Overdue report has a Standing
  column for the same, and no-statute requests no longer show an agency's
  estimate as a due date in any report. The correspondence table's
  Sent/Received column has a header.

## 1.4.2 (build 13) — 2026-12-12

### Added

- **Other addresses that are mine** (Settings → Requester). Mail sent from
  your requester email or from any address on this list is filed as sent
  by you; before, only the requester email counted, so mail from a work,
  school or assistant account was filed as received. The list is empty
  until you add to it. Backups carry it, and assistants read and change it
  as `other_addresses` in `get_settings` and `update_settings`.
- **Recheck Saved Mail…** (Settings → Requester) and the assistant tool
  `recompute_email_direction` settle again whether mail already saved was
  sent or received. Each request that changes gets a timeline entry, and
  the whole recheck is one Undo (Edit → Undo in the app, `undo_change` or
  Assistant Activity for the tool).

### Fixed

- **Sent and received are decided by whole addresses.** Mail was marked
  as sent when its From line merely contained the requester email, so
  `notjordan@example.org` counted as `jordan@example.org`. The sender's
  address now has to match exactly, and a name shown beside the address
  never counts. This applies to mail dragged onto a request, to imports
  and to `file_correspondence`.

- The assistant helper (`custodian-mcp`) no longer crashes when an assistant
  sends several requests at once. It answered each request on its own thread
  and let them overlap inside Core Foundation's message-port send, which isn't
  safe on the shared port; sends to the app are now taken one at a time
  (waiting for the app and for approval still overlap).

## 1.4.1 (build 12) — 2026-12-03

Version 1.4 (build 11) was never published; 1.4.1 is the first release
after 1.3.2 and carries everything under 1.4 below as well.

### Fixed

- **Due dates could be a day or two early.** A New Jersey township
  received a request on Thursday, November 19, 2026 and was closed
  November 26 and 27. Custodian counted November 27 as a business day,
  showed the request due December 1 and overdue from December 2; the
  township's own receipt said December 3. Four things are corrected:
  - **The Friday after Thanksgiving is closed in New Jersey.** The State
    works that day, but counties and towns close, and most OPRA
    requests go to them. A State agency's date is one business day late
    in that week, never early.
  - **A request that arrives on a weekend or holiday is received the
    next business day**, under every law counted in business days. A
    request sent on a Saturday used to count Monday as day one; Monday
    is day zero.
  - **A later date the agency gives is the due date.** When a receipt
    or reply says "due December 3" and the law's count says December 2,
    the request is due December 3 everywhere: badges, lists, the
    Dashboard, reminders and exports. An earlier date from the agency
    never shortens the deadline. The Tracking card shows both.
  - **Due means by the end of the day.** A request is "Due today" all
    day on its due date, and overdue (and due a follow-up) from the
    next business day. Assistants can no longer set a follow-up on or
    before the due date without giving a reason.
- **Federal FOIA: December 24 and 26, 2025 were not working days**
  (Executive Order 14371 closed executive departments and agencies).
- **Open requests are counted again once**, the first time this version
  opens a library. A due date only ever moves later; one that is
  already later (the agency's own date, an imported date) is kept, and
  finished requests keep the dates they had. Nothing is added or
  removed.

### Added

- **An agency's own closed days.** An agency's page has Closed Days: one
  date per line, like `2026-12-24 Christmas Eve`. They stop counting as
  business days for that agency's requests, and its open requests are
  recounted, each with a timeline entry. Schema V11 adds the one field;
  the upgrade is automatic.
- **UK Freedom of Information Act 2000** as a law: 20 working days from
  receipt, leaving out bank holidays in any part of the United Kingdom
  (so St Andrew's Day and 2 January don't count for an authority in
  England), with the public-interest extension, internal review, the
  Information Commissioner and the Tribunal.
- **Holiday calendars are pinned to what governments published** for
  2025 through 2028: New Jersey (State payroll calendars), federal (OPM)
  and the United Kingdom (gov.uk), each with its source in the code and
  a test for every year.
- **Assistants: a request under no statute.** `create_request` and
  `update_request` take law `other` for an archive, a company or a
  foreign body: no due date is invented, and the follow-up counts from
  the last contact. Correcting the law of a request already filed works
  its due date out again and says so on the timeline.
- **Assistants: filing an email keeps the request in step.**
  `file_correspondence` moves the last reply date when the email is from
  the agency; with `reply_kind` it records the acknowledgement (or other
  reply) and with `confirmation_number` the agency's number, in one
  call. `record_reply` takes `confirmation_number` too.
- **Assistants: a warning when an email looks misfiled.** If the sender
  matches neither the request's agency nor anyone on its mail, or the
  email names another request's confirmation number, the answer carries
  `warnings` and names the requests it does match; the email's date is
  not taken as a reply, and recording a reply or number from it is
  refused unless the assistant confirms.
- **Assistants: "may this be chased yet?"** Every request reports
  `due_basis`, `deadline.past_due` and `deadline.earliest_chase_date`.

### Also added since 1.4


- **Reading a reply.** Drop an agency's reply on a request (PDF, scan,
  .eml or text) and Custodian files it as before, reads it on this Mac
  and says at the top of the request what it suggests. Review… lists
  each change with the words it came from: mark acknowledged, record an
  extension, note the date the agency says it will answer by, add a
  fee, record the exemptions cited, record pages released and withheld,
  and record the response.
  - Nothing is switched on to begin with and nothing changes until you
    press Apply. Dates, amounts, page counts and the outcome can be
    corrected first. Each change is made through the same step as its
    own sheet, is dated the day of the reply, names the document on the
    timeline, and is its own Undo.
  - Extension dates come from the deadline engine: the date the letter
    names, the law's own extension when the letter invokes it, or a
    number of business or calendar days counted from the current due
    date on the law's holiday calendar.
  - Exemptions are matched against the request's law: by subsection
    ("(b)(6)", "Exemption 6"), by citation or by name.
  - Right-click a filed attachment or email → Read for Updates… reads
    it again. Nothing leaves the Mac, and there is no change to stored
    data.
- **Batches: one request sent to many agencies.** File → New Batch…
  (⌥⌘N) takes a name, the records you want and any number of agencies,
  and makes one draft request per agency. Each is an ordinary request
  under that agency's own law, with its own reference number and, once
  filed, its own deadline from the deadline engine.
  - A batch has a row under Batches in the sidebar and a page of its
    own: a progress bar, totals, and a sortable grid with one line per
    agency showing who was sent it, who answered, pages released and
    withheld, and fees charged and owed. The figures are the same ones
    the request list, Dashboard and reports show.
  - Mark Batch Submitted files every unfiled request in one step and
    shows each law's due date first. Add Agencies drafts the request
    for more agencies. Every step is one Undo.
  - Save Letters writes one PDF per agency, each from the template that
    fits that request's law. Export Progress saves the grid as a CSV.
  - Requests already in the library can be grouped: right-click → Add
    to Batch, or drag them onto a batch. Removing a batch only ungroups
    its requests.
  - Request exports carry "Batch" and "Batch ID" columns and imports
    read them back, so a batch survives a round trip.
  - Assistants get `list_batches`, `get_batch`, `add_to_batch` and
    `remove_from_batch`.
- **Appeal packets.** Request → Export Appeal Packet… (and Export
  Packet… on the appeal card) writes the record an appeal attaches as
  one PDF: a summary, the request, the chronology, the exemptions
  claimed and pages released, an exhibit index with page numbers, then
  each exhibit behind a cover page, oldest first. Choose the venue and
  the exhibits; records the agency released start unticked.
  - The wording comes from the request's law. A GRC complaint names a
    Complainant and a Custodian of Record, a FOIA appeal a Requester
    and an Agency, a court a Plaintiff and a Defendant; the other 56
    laws get wording from their own terminology
    (`PublicRecordsLaw.appealPacketProfile(for:)`).
  - PDF exhibits go in page for page, untouched and still searchable.
    Images, saved emails (headers and the whole text) and text files
    are set on pages. A file that can't be shown as pages is listed in
    the index, with its fingerprint, to send beside the packet.
  - The index says which exhibits still match the SHA-256 fingerprint
    taken when they were filed, and the last section prints each
    fingerprint and the timeline's newest seal. The PDF has a bookmark
    for every section and exhibit, and every page the packet sets is
    numbered against the whole file.
  - Making a packet adds one timeline entry with the PDF's fingerprint
    and changes nothing else. No schema change.

- **Agency track record.** An agency's page now opens with how it has
  treated your requests: median days to its first real answer, the share
  of deadlines it kept, the share of decided requests it denied, the
  typical fee (the median it charged) and the exemptions it cites most.
  Each figure says how many requests it rests on. They are the same
  figures Statistics and the By Agency reports print, and archived
  requests aren't counted.
- **The same in a line when you pick an agency.** The request editor
  says, under the agency, "Usually answers in 31 days, on time 60% of the
  time (12 requests answered)." once the agency has answered something.
- Assistants get it too: `get_agency` returns the agency's scorecard.
- **Letters for every law.** Three new built-in templates work under any
  of the registered laws, the 50 states and D.C. included: **Standard
  Request (Any Law)**, **Follow-Up on Pending Request (Any Law)** and
  **Appeal of a Denial (Any Law)**. They name no statute themselves. The
  statute's full name and citation, the title of the official the letter
  goes to, what the law calls a request, and the response period come
  from the request's law, so a Pennsylvania letter cites the Pennsylvania
  Right-to-Know Law (65 P.S. § 67.101 et seq.) and its 5 business days,
  and an Ohio letter names no deadline, because Ohio sets none. OPRA and
  FOIA requests still start from the letters written for those laws.
- **Generate Letter, the Filing Helper and assistants now have a letter
  for every request.** A request under a law without its own template
  used to open a letter written for another law, and the Filing Helper
  had no letter text at all. They now pick, in order, a template tailored to the agency,
  one written for the law, then the any-law letter.
- **Draft Appeal for every state.** A denied request's appeal card
  offers a draft for any review made by letter (an agency head, an
  attorney general, an ombudsman, a records council). Courts get no
  draft: every court, suit and writ among the 114 appeal venues is now
  marked as one.
- **New placeholders for your own templates:** `{{LAW_NAME}}`,
  `{{LAW_CITATION}}`, `{{LAW_SHORT_NAME}}`, `{{REQUEST_NOUN}}`,
  `{{CUSTODIAN_TITLE}}`, `{{DENIAL_TERM}}`,
  `{{RESPONSE_DEADLINE_SENTENCE}}`, `{{RESPONSE_PERIOD_SENTENCE}}` and
  `{{APPEAL_VENUE}}`.

### Stored data

- **Schema V10.** Batches add one table and one optional link on each
  request. The library migrates on first launch; nothing existing is
  changed or removed, and no request starts in a batch. Back up first
  (Settings → Backup). A library opened by this version can't be opened
  by an older one.
- On first launch the three new letter templates are added to an
  existing library; nothing else is touched, and templates you have
  edited keep your text.

### Changed

- **The sidebar has six sections instead of eight:** Dashboard, All
  Requests, Documents, Reports, Agencies and Letters, in one block above
  your smart lists and workspaces. ⌘1–⌘6 count down them. A window last
  left on Contacts, Generator or Templates reopens on the section that
  took it in. Nothing stored changes.
- **Contacts live on their agency's page.** Each agency lists its people
  under Contacts, with New Contact, email and delete; clicking one opens
  its details. The agency list's filter matches contact names, ⌘K still
  finds people, and contacts with no agency wait at the top of the agency
  list until you open them or give each an agency. Deleting an agency
  keeps its contacts and says so.
- **Generator and Templates are one Letters section.** Templates on the
  left; on the right, the Letter | Template control switches between the
  finished letter and the template's wording. Generate Letter on a
  request opens it on that law's request letter, as before.
- **The Dashboard is about today.** It keeps Up Next, Overdue, Due This
  Week and Open Requests, adds Follow-Ups Due, documents waiting for
  review and Fees to Pay, and says All Caught Up when nothing needs you.
  The charts, response-time and rate cards and the exemption list it
  shared with Statistics are gone from here; they are all in Reports →
  Statistics, one click from the bottom of the Dashboard. The assistant
  `get_dashboard` tool returns what it always did.

## 1.4 (build 11) — 2026-12-02

### Security

- **Custodian locks itself.** With App Lock on, the app now locks when
  the Mac or its display sleeps, when the screen locks or another user
  switches in, and after it has gone unused (15 minutes by default; 1
  minute to an hour, or never). Turning App Lock off asks for Touch ID
  or the password first. Settings → Privacy & Security.
- **The lock screen covers everything.** The Import History window
  ignored the lock, a sheet that was open when the app locked stayed
  readable above the lock screen, the lock screen let the window behind
  it show through, and Quick Look stayed open. All four are closed, and
  the locked app no longer asks for Touch ID while it is in the
  background.
- **Backups can be encrypted.** Settings → Backup → Encrypt backups with
  a passphrase. Custodian asks for the passphrase at each backup (never
  storing it) and writes a `.custodianbackup` file: AES-256-GCM, key from
  PBKDF2-HMAC-SHA256 with 600,000 rounds, Apple's own cryptography.
  Restore recognises an encrypted backup and asks for its passphrase.
  There is no recovery if the passphrase is lost.
- **A restored backup can no longer loosen security.** A backup made
  with App Lock off used to switch the lock off on the Mac it was
  restored to. Restoring now only ever tightens the lock settings.
- **A crafted backup or file path could reach outside the library.** A
  backup whose database or attachment folders were symbolic links is
  refused, and a stored file path containing `..` can no longer read,
  move or delete a file outside the attachment library.
- **Malformed zip, .xlsx and .docx files** with out-of-range sizes or
  offsets could crash the app on import. They are now rejected.
- **A report exported as CSV** could carry a spreadsheet formula in a
  text cell (the request export already guarded against this).
- **Assistants can't attach your private files.** The assistant helper
  refuses to upload hidden files and folders in your home folder (SSH
  keys, credentials, shell history), most of `~/Library`, and system
  credential stores.
- **Refresh from FOIA.gov** checks that every request goes to
  `https://api.foia.gov` and keeps nothing on disk from the session.

### Added

- **Linked requests.** Request → Link to Request… ties a follow-up,
  resubmission, narrowed version or appeal to the request it builds on
  (or marks two as the same request or simply related). Each request
  lists the other from its own side, one click away.
- **Release ledger.** Request → Record Release… records the pages a
  response released in full, released in part and withheld. A request
  totals its releases and shows the share withheld.
- **Contact log.** Request → Log Contact… (⇧⌘L) puts a call, portal
  message or conversation on the timeline, with who it was with and
  what was promised. It is sealed like every other entry.
- **Topic and identifiers show on the request.** Both were stored but
  hidden; they are on the tracking card and editable in the inspector.
- Assistants can do all of it: `link_requests`, `unlink_requests`,
  `record_release`, `update_release`, `remove_release`, `log_contact`
  and `update_form`, each with Undo. Export and import carry page
  totals and links.

- **Tamper-evident timeline.** Every timeline entry is sealed when it is
  written: a SHA-256 over the entry and the seal of the entry before it.
  An entry changed outside Custodian no longer matches its seal, a
  removed one leaves a gap in the numbering, and the newest seal stands
  for the whole history, so a copy of it kept elsewhere (every evidence
  package carries one) shows later that nothing before that day was
  changed. Entries already in the library are sealed on first launch and
  marked as sealed after the fact. The seals use no secret: they show a
  change, they do not stop someone who rewrites all of them. **This
  changes stored data (schema V8); back up first.**
- **Verify Integrity.** Request → Verify Integrity… (one request) and
  File → Verify Library Integrity… compare every document and saved
  message with the SHA-256 fingerprint taken when it was filed and every
  timeline entry with its seal, and list what changed, went missing or
  was removed. Files from before fingerprints were kept get one on the
  first check. Nothing is repaired or removed. Assistants have the same
  check as `verify_integrity`.
- **Evidence packages.** Request → Export Evidence Package… writes one
  request as a zip for an editor, a lawyer or the GRC: the files byte
  for byte, the request and its timeline with every seal, a manifest
  saying which files still match their intake fingerprint, and a `SHA256SUMS` anyone can
  check with `shasum -a 256 -c` and no Custodian. The package's own
  fingerprint is shown, and noted on the request's timeline. It can be
  encrypted with a passphrase (`.custodianevidence`); File → Open
  Encrypted Package… opens one.
- **A filter bar and smart lists in the request list.** Click Filter above
  the list to narrow it by status, agency, law, tag, county, municipality,
  date filed, fees and records received, in any combination, on top of
  the quick filters (Open, Overdue, Due This Week, …). Each filter is a
  chip you can change or remove. Save keeps the combination as a smart
  list in the sidebar, which always shows the unarchived requests that
  match now, with a count. Smart lists live in your settings and are
  included in backups; no change to the library's format.
- **Redactions that didn't redact are flagged.** Every PDF is checked
  when you attach or import it (and once for the PDFs already in your
  library) for boxes, white-out, black highlights and unapplied redaction
  marks that cover text still in the file. A flagged PDF shows **Hidden
  text** on its row and in Documents, with the pages and the number of
  covered areas; Documents has a **Hidden Text** filter. Custodian never
  shows the covered text and never changes the file, and the results are
  kept outside the library and its backups. Assistants get the same
  answer from `check_redactions`.
- **Every file is fingerprinted when it arrives** (SHA-256), documents
  and saved mail alike, so Custodian can later show that a file is the
  one the agency sent. **Copy SHA-256 Fingerprint** is in a document's
  context menu; the check itself and its screens come next.
- **Save a Copy Without Metadata…** (right-click a PDF or image, on a
  request or in Documents) writes a copy without the author, software,
  device, location and date details, and tells you what it left out. The
  original is never changed. A PDF keeps its pages, text, links and
  annotations; a JPEG or HEIC is re-encoded at high quality. The copy is
  checked before it is kept. Word and Excel files are refused: save
  them as PDF first.
- **Follow-up reminders.** A request's follow-up date used to have a
  badge and a filter but never told you. It now gets a notification at
  9 AM that day, like deadlines do (Settings → Notifications → A
  follow-up is due). When it falls on the morning of the request's
  overdue alert, the one alert says both.
- **Snooze a follow-up.** Chased an agency and want to look again later?
  **Snooze Follow-Up** for 1 day, 3 days, 1 week or 2 weeks: from the
  notification itself (1 day or 1 week), the Request menu, the
  right-click menu on one or many requests, the calendar menu on the
  Tracking card, or the menu bar. The request leaves the Follow-Up Due
  filter and badge until then and reminds you again that morning. A
  snooze that would end on a weekend or holiday ends the next business
  day, and each one is logged on the timeline. It changes nothing about
  the response deadline: an overdue request stays overdue.
- **A badge on the Dock icon** with the number of overdue requests, the
  same number as the dashboard's Overdue tile. Settings → Notifications
  can make it count follow-ups due instead, or turn it off.
- **Custodian in the menu bar.** A menu of what is overdue, due this week
  and ready for a follow-up, with each request one click from opening
  and Snooze on each follow-up. Titles are hidden while the app is
  locked. Turn it off in Settings → General.
- **Clicking a Custodian notification opens its request**, and reminders
  now appear while Custodian is the app in front.

### Changed

- **Forms live on the agency's page.** The Forms section is gone from
  the sidebar; each agency now has an Official Forms section. A form
  added earlier goes to the agency in its municipality, and one that
  can't be matched waits at the top of the agency list for you to
  place. No form is removed. Go menu shortcuts now run ⌘1 to ⌘8.
- **Seven leftover register fields are retired.** The request type and
  kind, status note, file references, related request numbers and sync
  stamps left by the old records-register sync were stored but shown
  nowhere. Every request that had any gets one note, "Kept from the
  records register", with all of them word for word, and related
  request numbers that match a reference number become links. **This
  changes stored data (schema V9); back up first (Settings → Backup).**

- **The Search section is gone from the sidebar.** Its filters moved to
  the request list (above), and ⌘K still searches everything. ⌘K now
  lists a few hits of each kind, so requests no longer crowd out the
  documents, emails and notes that match. The request list's search
  field also finds a request by its tags. Go menu shortcuts moved up one:
  Reports is ⌘4 through Forms at ⌘9.
- **"Assigned to" shows only in a library that uses it.** If no request
  has an assignee, the field is gone from the New Request sheet, the
  inspector and the request list's filters. Any value you have stays, and still
  exports, imports and shows to assistants.
- **Suggest Columns** in a spreadsheet import appears only when some
  column wasn't recognized by its header. When every column already has a
  field, there is nothing for it to suggest.
- **Export has two formats, CSV and JSON.** "CSV for Excel" and Markdown
  are gone: the one CSV now opens correctly in Excel and Numbers alike,
  and still imports back. Assistants' `export_requests` takes `csv` or
  `json`.
- **Choosing an agency, a request or a law no longer opens a menu the
  size of the screen.** With hundreds of requests and agencies, every
  such pop-up listed one item per record. They are now a small searchable
  list: type any part of the name (any word order, accents ignored,
  initials like "fbi" work), move with ↑ ↓, press Return. The agencies
  and requests you used most recently are on top; laws are alphabetical
  with the ones your library files under first. This covers the request
  editor and inspector, the Generator, Templates, Contacts, Forms, the
  agency and workspace editors, the Setup Assistant, and the import
  review (where a document goes, and which agency a spelling means). The
  report builder's Workspaces, Laws, Agencies, Statuses and Tags filters
  tick their choices from the same searchable list.
- **The Generator can write for any request**, not only the 40 most
  recently changed.
- **Tags:** the inspector lists the tags you already have, searchable, so
  the same tag isn't typed twice under two spellings.
- **An agency's page** shows its newest 8 requests with Show All, instead
  of every request it ever received.
- **File on Request** in Documents also finds a request by its reference
  number.
- **Settings is reorganized** like System Settings: a sidebar of panes
  with a search field, in place of a row of tabs that had run out of
  room. Requester details have their own pane, Backup has its own pane
  (out of "Storage & Sync", which no longer syncs anything), and the mail
  app choice moved into General. A new Requests pane holds the law new
  requests usually use, with a worked example of its deadline (before, it
  could only be set in the Setup Assistant), and the status editor, which
  is no longer a pane of its own.
- **Documents you add are copied into Custodian**, and linking to files
  where they are is under Advanced in Settings → Storage, with what can
  go wrong spelled out. The Setup Assistant no longer asks.
- The Backup pane says when you've never backed up, or the last backup is
  a month old.

### Fixed

- **Reminders could be on and never arrive.** If macOS wasn't allowing
  Custodian to show notifications, Settings said nothing. Notifications
  now shows a warning with a button that asks macOS, or opens its
  notification settings.
- **Backups left out three settings**: the usual law, the column mappings
  Import remembers, and whether the sample library is loaded. They now
  round-trip, and a test fails when a new setting is neither backed up
  nor deliberately left out.
- **Renaming a status only stuck if you pressed Return**, and changing
  "Counts as open" wasn't saved until something else saved. Both now save
  when you finish the edit. A status's color swatch, which had been
  drawn as a bare arrow, shows its color and opens a palette of named
  colors, and adding a status whose name is taken says so.
- **Assistants could set a reminder lead time of at most 10 business
  days** while Settings allowed 14. One limit (14) applies everywhere.
- **Report charts were unreadable.** In every bar chart the names were
  struck through by the bars and sat one row above their own bar, so
  "Requests by Workspace" looked as if it disagreed with its table (the
  figures were always the same; the labels were misplaced). Cause: the
  charts relied on Swift Charts' automatic category axis, which draws
  each name inside the plot at the top edge of its row. Names now have a
  column of their own beside the bars, long agency names truncate with
  the full name on hover, each figure sits after its bar, and the chart
  is as tall as its bars need (up to 12; the table has every row).
- **Charts drew "nothing to measure" as 0.** An agency with no
  acknowledgement on record showed a stray "0" for its median. Groups
  with no figure are left out of the chart, and a chart that would be
  nothing but zeros is not drawn.
- **Agency Response Times** charted days to acknowledge while sorted by
  days to first response. It charts the figure it is sorted by.
- **Column and line charts** wrap long group names onto two lines and
  thin out month labels instead of cutting them to "Ja…"; count axes use
  whole numbers; percentages always run 0 to 100%.
- **Donuts** with more than eight groups sum the small ones into
  "Other" so the ring still adds up, and the key shows each share.
- **Report tables** open every column wide enough for its title
  ("Median Days to First Response" was "Median Days t…"), and the totals
  under the table keep their full titles, scrolling sideways in a narrow
  window instead of shortening to "On-Time R…".
- **Statistics:** the Deadlines, Deadlines by Law and Exemptions cards
  had the same struck-through labels; "How Requests Were Sent" was a
  single gray ring; bucket names were cut short. All fixed with the same
  chart code the reports use.

## 1.3.2 (build 10) — 2026-12-01

Assistants can do what you can do.

### Fixed

- **Opening Documents pushed the whole window up** under the title bar
  when the library held Acrobat PDF portfolios: the unpack banner asked
  for more height than the screen had. With a filter that matched
  nothing, the banner now stays at the top instead of floating mid-window.
- **Your library could be emptied at launch.** With iCloud sync on, a
  library that last synced under the app's old name was treated by
  CloudKit as belonging to a different iCloud account, and CloudKit's
  reset deleted every request, document and workspace. iCloud sync is
  removed: the library always opens locally. Each launch now keeps a
  safety copy of the database, and a library that won't open is copied
  aside and offered for restore, never replaced with an empty one.
- **Restore from Backup put the database in the wrong place** since the
  library moved into the App Group container in 1.2. It now restores to
  where the app opens it, and a library still in the old location is
  brought over instead of starting empty.

### Removed

- **iCloud sync** (Settings → Storage & Sync, and the Setup Assistant),
  and with it the app's iCloud and push entitlements. Release builds that
  carry either are refused.
- **The hidden records-register and corrections code.** The register
  sync, the Hub folder, Apply Corrections File… and the switch that turned
  them on are gone. Nothing in a library is removed: the fields they
  wrote stay in the database.

**This release changes stored data. Back up first (Settings → Storage &
Sync → Back Up Now…).** The upgrade is automatic and only adds fields
(the agency-received date and clock stops).

### Added

- **Reports, rebuilt.** A Statistics page (open, overdue, deadlines kept,
  median days to first response and to completion, release, denial and
  appeal rates, fees; charts of filed vs. resolved by month, backlog,
  outcomes, deadlines by law, response-time and overdue-age buckets, an
  agency scorecard, exemptions and fees by month), a library of 48
  reports in eight groups (deadlines and compliance, agency scorecards,
  outcomes, fees, appeals and exemptions, activity, and dated
  chronologies for complaints and appeals), and a report builder: pick
  the columns, or group by any of 20 dimensions with any of 43 figures,
  filter by workspace, law, agency, status, outcome, tag, period and
  flags, sort, keep the top N, and chart it. Save reports under My
  Reports; export CSV, Excel CSV or PDF, or print. Deadlines and overdue
  figures come from the same rules as the Dashboard. Saved reports are
  kept in settings and carried in backups (no change to stored data).
- **Reports for assistants:** `list_reports`, `run_report`,
  `get_statistics`, `save_report` and `remove_report`.
- **A designed installer window.** The disk image opens on a branded,
  correctly sized window with Custodian and the Applications folder side
  by side and an arrow to drag along, instead of a large empty window.

- **Reference numbers.** Every request can carry your own number
  ("R-042"), separate from the agency's confirmation number. It shows as
  a chip in the request list and on the tracking card, is edited in the
  New Request sheet and the inspector, sorts naturally (Sort → Reference
  No.), is searchable, and is unique. Once your library numbers its
  requests, new ones take the next number. R-numbers already in a library
  appear unchanged.
- **Assistants match the app.** Every button, menu item and setting now
  has an assistant tool that does the same, or a stated reason it's yours
  alone (deleting requests or workspaces, backups, app lock,
  assistant access). The list is in Docs/MCP-PARITY.md, and a test fails
  if the app gains an action without one.
- **Large files from assistants.** Up to 200 MB a file, sent in pieces and
  checked by SHA-256, so neither the helper nor the app holds the whole
  file in memory. Imports can carry 1 GB in all. Your own imports stay
  unlimited.
- **Remove, rename and move** documents, emails, notes, fees, timeline
  entries, appeals and exemptions, with Undo bringing removed files back.
- **No duplicate files.** The same file attached twice to a request, or an
  email whose Message-ID is already filed, is recognised and nothing is
  added. Documents now carry their SHA-256.
- **Interim replies.** Record Reply… (and `record_reply`) logs an
  acknowledgement, fee notice, clarification request or extension notice
  and sets the last reply date.
- **Stopping the clock.** Stop Clock… and Restart Clock… suspend the
  statutory deadline (OPRA, *Moore v. Old Bridge*); the days it was
  stopped move the due date out.
- **Date corrections.** Correct Filed Date… works the deadline out again;
  a separate agency-received date starts the clock when the agency got
  the request later than you sent it.
- Assistants can set the register number, start and update appeals, and
  reopen a resolved request with a reason that goes on the timeline.
- **Eleven Northeast laws.** Connecticut, Delaware, the District of
  Columbia, Maine, Maryland, Massachusetts, New Hampshire, New York,
  Pennsylvania, Rhode Island and Vermont, each with its own response clock,
  state holiday calendar (Saturday holidays stay put in New York and
  Massachusetts and move to Monday in Rhode Island), extension tracks,
  appeal venues and filing windows, exemption catalog, practice notes and
  draft checks. Sourced research for each is in
  [Docs/Jurisdictions](Docs/Jurisdictions). No schema change.

- **Official links.** A law can list its official portals, statute, forms,
  guidance and appeal bodies, shown in the request inspector.

- **Thirteen Western state laws.** Alaska, Arizona, California, Colorado,
  Hawaii, Idaho, Montana, Nevada, New Mexico, Oregon, Utah, Washington and
  Wyoming now appear in every governing-law picker, each with its own
  response clock, state holiday calendar, extension tracks, appeal venues
  and filing windows, exemption catalog, practice notes and draft checks.
  Where a law has two clocks, it is listed twice: Idaho (resident and
  nonresident), Montana (state agencies and local government) and Alaska
  (executive agencies and everyone else). Arizona and Montana's local
  governments have no fixed deadline. Sourced research for each state is in
  [Docs/Jurisdictions](Docs/Jurisdictions), with anything not confirmed
  from a primary source marked unverified. No schema change.

- **Twelve Midwest state laws.** Illinois, Indiana, Iowa, Kansas,
  Michigan, Minnesota, Missouri, Nebraska, North Dakota, Ohio, South
  Dakota and Wisconsin, each with its own response clock, state holiday
  calendar (Truman Day, Arbor Day, Native Americans' Day, Good Friday,
  election days, Michigan's and Wisconsin's Christmas and New Year's Eves),
  extension tracks, appeal venues and filing windows, exemption catalog,
  practice notes and draft checks. Minnesota is listed twice: public data
  (no fixed deadline) and data about you (10 business days). Iowa, North
  Dakota, Ohio and Wisconsin have no fixed deadline. Sourced research for
  each state is in [Docs/Jurisdictions](Docs/Jurisdictions), with anything
  not confirmed from a primary source marked unverified. No schema change.

- **Fourteen Southern state laws.** Alabama, Arkansas, Florida, Georgia,
  Kentucky, Louisiana, Mississippi, North Carolina, Oklahoma, South
  Carolina, Tennessee, Texas, Virginia and West Virginia, each with its own
  response clock, state office-closure calendar (Texas counts its
  skeleton-crew days and never moves a weekend holiday; Louisiana counts
  Mardi Gras and the Governor's proclaimed days), extension tracks, appeal
  venues and filing windows, exemption catalog, official links, practice
  notes and draft checks, including residency reminders where only
  citizens may ask (Alabama, Arkansas, Kentucky, Tennessee, Virginia, and
  Louisiana's Governor's office). Florida, North Carolina and Oklahoma set
  no fixed deadline. Sourced research for each state is in
  [Docs/Jurisdictions](Docs/Jurisdictions). No schema change.

- **FOIA tolling.** When a federal agency stops the clock to ask you for
  information (once per request) or to settle fees, **Record Tolling…**
  on the request (and in the Request menu) records when the clock stopped
  and when the agency got your answer. The working days that were left
  run again from that day, on the federal holiday calendar
  (5 U.S.C. § 552(a)(6)(A)(ii)), and the timeline notes how many days were
  tolled. No schema change.
- **The full federal FOIA directory.** Add Federal Agencies… now lists
  409 offices from FOIA.gov's agency list, up from 31: each with its
  intake email, mail address, portal or FOIA.gov request form, public
  liaison, reading room, median processing days, and, for 319 of them,
  the agency's own appeal window and where to send an appeal, sourced to
  its FOIA regulations. Search it by name or department; agencies that
  take requests only online (DHS since January 2026) say so.
- **Refresh from FOIA.gov** (Settings → Agencies) downloads FOIA.gov's
  current agency list when you press it, and only then. It is read-only,
  sends nothing but an API key (FOIA.gov's shared demo key, or your own
  free api.data.gov key, kept in the Keychain), and keeps the curated
  details where FOIA.gov's data is stale. Use Bundled Directory goes back.
  This is the app's only outgoing connection apart from update checks.
- **Filing Helper** (toolbar and Request menu). FOIA.gov and agency
  portals split a request into separate boxes, so pasting one letter
  isn't enough: the helper lists each answer (subject, description, fee
  category, the most you'll pay, expedited processing, delivery format,
  your contact details, the full letter) with its own Copy button, and
  opens the agency's FOIA.gov form, its portal or a new email. Nothing is
  submitted for you; FOIA.gov has no submission API.
- **FOIA fee limits.** When an agency misses its deadline (or sends its
  unusual-circumstances notice late), the fees section says which fees
  it may no longer charge for your requester category
  (5 U.S.C. § 552(a)(4)(A)(viii)).
- **Federal official links:** the statute, FOIA.gov, the DOJ Guide and
  regulations, and OGIS, in the request inspector.
- **Acrobat PDF portfolios open everywhere.** A portfolio (the PDF that
  only says "open this PDF portfolio in Acrobat X") is unpacked when you
  attach or import it: it becomes one ordinary PDF of the documents
  inside, in the portfolio's order, with a bookmark for each, and other
  files inside (spreadsheets, Word files) join the same request. The
  original is kept beside it (right-click → Show Original Portfolio in
  Finder). Imports match on the text of the documents inside, not the
  cover. Documents offers to unpack portfolios already in the library.
  No schema change.

### Changed

- **Federal FOIA guidance corrected** against the statute, DOJ OIP and
  agency regulations: appeal windows vary by agency (DHS and SBA allow 90
  working days, some count from receipt), OGIS contact details, expedite
  decisions due in 10 calendar days, misrouted requests (10 days to reach
  the right component), constructive exhaustion when an agency misses its
  deadline, and shutdowns not stopping the clock. Custodian still counts
  the conservative 90 calendar days from the letter.
- **Undo is precise.** Undoing an assistant's change takes back only what
  it did, so it works after later, unrelated changes. It's refused only
  when a later change depends on it.
- The assistant rate limit is 120 changes a minute; imports and uploads
  don't count, and a refusal says how long to wait.

### Fixed

- **New Jersey OPRA, checked against the law as amended by P.L. 2024,
  c. 16.**
  - Lincoln's Birthday is no longer a holiday on the OPRA calendar: State
    offices stay open on February 12 (N.J.S.A. 36:1-1(d)). OPRA deadlines
    worked out from now on that run over February 12 end a business day
    sooner; due dates already stored don't move.
  - Complaints to the Government Records Council have the same 45-day
    filing deadline as court (N.J.S.A. 47:1A-6). New appeals get it;
    appeals already started keep the deadline they were given.
  - The 14-business-day "redaction" extension was really the Daniel's Law
    review track, and is now named that. The storage track runs up to 21
    business days from the custodian's notice, not from your request.
    Extensions already granted keep their dates.
  - The commercial-purpose and legal-proceeding certifications are marked
    required on every request; fees in court are discretionary; the
    personal-information exemption lists what the statute covers; and two
    exemptions added in 2024 (indecent images, minors' identifying
    information) are in the catalog.
  - The correspondence check uses the statute's wording (job title or
    accounts, subject matter, reasonable time period) and covers text
    messages and social media. The footage check no longer fires on
    body-worn camera requests, which a different statute covers.

## 1.3 (build 8) — 2026-11-30

A Setup Assistant for new libraries, and importing from anywhere.

**This release changes stored data. Back up first (Settings → Storage &
Sync → Back Up Now…).** The upgrade is automatic and only adds fields.

### Added

- **Setup Assistant.** Seven short, skippable steps on first launch: about
  you, storage and sync, workspaces, bringing in what you have, deadlines
  and reminders, and a summary of anything worth a look. It resumes after
  a quit, says where each choice lives in Settings, and reopens from
  Help → Setup Assistant… or the empty request list.
- **Sample data.** Explore with Sample Data adds seven invented requests as
  one import; Remove Sample Data in the sidebar takes them out again.
- **File → Import…** (⇧⌘I) for everything, also from toolbar buttons,
  drops on the window or Dock icon, Open With in the Finder, and a
  Shortcuts action, **Import into Custodian**.
- **Requests from spreadsheets:** CSV, TSV, Excel (.xlsx), JSON and pasted
  tables. Many more heading spellings, a live preview of the first rows,
  remembered column choices, a table that maps your status wording,
  agency names matched across spellings ("Twp." and "Township", "NJDOT"),
  due dates computed unless the sheet gives one, and a dry run that shows
  what will be added, updated, skipped or needs you before anything is
  written. Rows that only look like an existing request are never guessed.
- **Documents and email in bulk:** files, folders, zip archives and saved
  mail (.eml, .emlx) with their attachments. Each is filed on the request
  it belongs to by folder name, confirmation number, email thread or
  agency, with the reason shown; weaker matches are flagged Needs Review
  and the rest wait in the Inbox. Optional text recognition for scans,
  suggested status, fee and response changes you tick to apply, duplicate
  files skipped, original names kept. Big imports run in the background,
  can be stopped, and carry on after a quit.
- **Documents → Show:** Needs Review, Inbox and Imported Today, and a
  Document Type filter. Right-click to confirm, refile, start a new
  request from a document, or move it to the Inbox.
- **File → Import History.** Every import, what it brought in, and Revert,
  which also restores fields an import filled on existing requests. Undo
  works right after any import too.

### Changed

- File → Import Requests from CSV… is now File → Import…, and the import
  screen is new.

### Fixed

- If your library can't be opened (for example, it was last opened by a
  newer Custodian), Custodian now says so at launch and offers to quit.
  Before, it showed an empty library that looked normal, and nothing added
  to it was saved.

## 1.2 (build 7) — 2026-11-30

AI assistants can now use Custodian.

### Added

- **AI assistants (MCP).** Claude Desktop, Claude Code, Codex and any other
  assistant that speaks the Model Context Protocol can read your requests,
  deadlines, dashboard figures, agencies, contacts and documents, and, if
  you allow it, record responses, fees, payments, extensions, follow-up
  dates, milestones, notes, documents and emails, move and archive
  requests, and add new ones. Assistants start a helper inside the app
  (`Custodian.app/Contents/MacOS/custodian-mcp`), which opens Custodian in
  the background if it isn't running. Custodian never sends email, files
  anything with an agency or pays a fee, and there is no way for an
  assistant to delete anything. See Docs/ASSISTANTS.md.
- **Settings → Assistants.** Off until you turn it on, then read only until
  you choose "Read and Make Changes" or "Read, and Make Changes I Approve",
  where each change shows you what would change and waits for your yes
  (no answer in two minutes counts as no). Optionally limit assistants to
  chosen workspaces. Copy buttons give the setup for each assistant.
- **Window → Assistant Activity.** Every call an assistant made, what it
  changed (before and after) and how it ended, with one-click Undo, Export
  as JSON and Clear.
- **Safety built in.** Changes against out-of-date data are refused; a
  retried change happens once; at most 60 changes a minute; text copied
  from agency letters, documents and emails is marked as untrusted so an
  assistant treats it as data; long results come a page at a time.
  Custodian opens no network listener: the helper reaches the app through
  a local port only programs on this Mac can use, and only while access is
  on.

### Changed

- Custodian now has an App Group (`7WMQ9ZV6V8.aszeremeta.CustodianApp`),
  which is what lets the helper reach the app. Nothing in your library
  changes, and there is no schema change. Assistant settings and the
  Activity log aren't part of backups.

## 1.1.2 (build 6) — 2026-11-30

Archiving, a safer CSV import, and a tidy-up. Some tools in 1.1.1 only made
sense for one person's setup, and they are gone from what you see.

### Removed

- **Settings → Register** (register file, Hub folder, sync on launch, Sync
  Now), **File → Apply Corrections File…**, the Sync Register button on the
  dashboard, R-number chips and the R-Number sort. They were built to feed
  one particular library and were of no use to anyone else. Nothing runs at
  launch any more, and nothing is read from the Documents folder.

### Added

- **Archive requests.** Archive (⌃⌘A, the context menu, the toolbar, or
  drag onto Archive in the sidebar) hides a request without deleting it:
  it leaves every list but Archive and every dashboard figure, chart,
  report and reminder, keeps its status and history, and comes back
  unchanged with Unarchive. Undoable, and works on a multi-selection.
  Search still finds archived requests; exports and imports carry the
  archive date. Your existing library upgrades automatically (a small,
  one-field change to the store).
- **File → Import Requests from CSV…** (the old Import…, renamed). Pick a
  spreadsheet saved as CSV; Custodian recognises common columns (title,
  agency, filed date, due date, status, confirmation number, notes), shows
  how many requests are new before you import, and says afterwards how many
  were skipped.
- **Re-importing is safe.** A row is skipped when a request with the same
  confirmation number (at the same agency), or the same title, agency and
  filed date, is already in Custodian, so importing the same sheet twice, or
  an overlapping one, never makes copies.
- File → Export… is now **Export Requests…**. It already wrote CSV.

### Changed

- More column names are understood on import ("Filed Date", "Confirmation #",
  "Case Number", "Receipt Number" and similar).

## 1.1.1 (build 5) — 2026-11-30

### Added

- **Apply Corrections File…** (File menu). Applies a JSON list of edits to
  existing requests (status, recorded responses, extensions, appeals, fees,
  milestones, workspace moves, a few field edits) through the same code as
  edits made in the app, logs every change to a report saved in the app's
  Documents folder, skips edits already in place, and refuses the whole file
  if a request in it can't be found. An `apply-corrections.json` left in the
  Documents folder is applied once at launch and renamed `.applied`.

## 1.1 (build 4) — 2026-11-29

The first public release: Custodian is now free software under the GPL,
updates itself through Sparkle, and carries the records register and a
full sweep of fixes made since 1.0.

### Added

- **Software updates.** Sparkle 2.10.0 checks a signed appcast on GitHub
  Releases. Settings → General → Software Update chooses automatic or
  manual checks and automatic installs; Custodian → Check for Updates… sits
  under About. Development, test and CI builds never update themselves.
- **Open source.** GPL-3.0-or-later license, third-party notices,
  contributing guide, security policy, and a documented release process
  (`Scripts/release.sh`, `Scripts/publish.sh`, `Scripts/sparkle-key.sh`,
  Docs/RELEASING.md).
- **Mac conventions.** Undo and Redo for library edits; a Request menu for
  the request on screen; multi-select in the request list with bulk
  actions; drag requests onto a workspace in the sidebar; spacebar Quick
  Look for attachments; the window reopens to the last sidebar section and
  request; the Go menu covers every section in sidebar order; standard
  sidebar, toolbar and inspector menu items; the Delete key deletes the
  selected item after asking.
- **Backups** copy linked attachments into the archive and restore them,
  and carry the request sort order and register auto-sync setting.

- **Records register sync.** Settings → Register points Custodian at the
  Hub's `REGISTER.csv` (one row per request filed, keyed by R-number).
  `RecordsRegister` parses the file and owns the register-to-Custodian
  rules: governing law (federal agencies to FOIA, New Jersey to OPRA,
  anything else carries no US clock), submission channel, status wording,
  receipts versus placeholders and mail ids, Hub paths, related R-numbers,
  and agency-stated due dates.
- **Idempotent sync service.** `RegisterSyncService` creates one request
  per new row with a backdated timeline, adopts hand-entered requests
  (shared receipt number, or same venue and subject within three days),
  updates register-owned fields in place, logs a newer reply once, and
  moves a status only if it still equals what the last sync wrote, so edits
  made in Custodian win. An adopted open request takes the register's newer
  status; a recorded outcome is kept.
- **Follow-up policy.** `FollowUpPolicy` sets a follow-up date the business
  day after a request falls due (or after a later agency-stated date),
  twenty weekdays after the last contact for requests with no statutory
  clock, a manual date always wins, and resolved requests owe nothing.
- **Tracking card** on the request detail: agency, channel and recipient,
  filed date, receipt or case number, statutory due date (law and window),
  agency-stated due date, status with the register's wording, last reply,
  follow-up, related R-numbers, and Hub files opened through a
  user-chosen Hub folder.
- **Request list:** R-number chip, a follow-up badge once one is due, and a
  Follow-Up Due filter.
- **Settings → Register:** choose the register file and Hub folder
  (security-scoped bookmarks), Sync Now, sync on launch, last-sync summary,
  and the requests in Custodian that the register does not list.
- **Schema V4** with fifteen additive register fields on `RecordsRequest`;
  V3 becomes a frozen snapshot, with a V3 to V4 lightweight migration
  stage and an on-disk migration test.
- Tests for register parsing and classification, idempotent sync,
  adoption, follow-up policy, and OPRA and FOIA due dates across
  Thanksgiving and Christmas.
- **DEBUG demo library:** `-demoData` runs the app on an in-memory library
  of invented records, for UI work and screenshots
  (`Scripts/capture-screenshots.sh`).
- A **No Workspace** scope for reports.

### Changed

- **One deadline agenda** feeds the dashboard tiles, Up Next, Needs
  Attention and the request list's Overdue and Due This Week filters, so
  their counts always agree; "days late", follow-up badges and "due soon"
  notifications all count business days. Each year's holidays are worked
  out once instead of for every day counted.
- **Dashboard:** rolls over at midnight; stat cards in a row share a
  height and wrap to two rows when narrow; fee math settles per request and
  the Fees tile leads with what is owed; Requests per Month counts the
  submitted date only; agency names sit beside their bars; Up Next says
  what it leaves out past 20 entries.
- **Reports:** Request Summary is a native, sortable, full-width table with
  a stable order for ties; one set of rows feeds the preview, CSV and PDF;
  response times are labeled as calendar days.
- **Requests:** All Requests sorts by date submitted by default, with a
  Sort menu (including R-number); badges stay on one line; a resolved
  request no longer says "Due …"; one rule decides when a follow-up is due,
  and follow-up dates and deletions go through the workflow service.
- **One main window**, with the standard sidebar, toolbar and inspector menu
  items; the Go menu covers every sidebar section in sidebar order.
- Shipped colors resolve to adaptive system colors.
- New Jersey agencies in the register are recognised by the state, any of
  its 21 counties, an NJ address, or a municipality in no other state,
  instead of a fixed list of towns.
- Signed with the maintainer's own Developer ID team (7WMQ9ZV6V8), the
  same team as earlier builds.
- **New bundle identifier `aszeremeta.CustodianApp`** and iCloud container
  `iCloud.aszeremeta.CustodianApp`. The old App ID `aszeremeta.Custodian`
  can't be registered on team 7WMQ9ZV6V8, and without it the iCloud
  entitlements can't be provisioned. On first launch Custodian copies the
  library, attachments and settings from the old `aszeremeta.Custodian`
  container (read-only; the old container is never changed) before the
  store opens; any library already in the new container is kept in a
  PreMigration safety folder. Linked attachments and the register file must
  be chosen again, because their sandbox bookmarks belonged to the old app.
- The XCTest host now runs on an in-memory library, so a test run can
  never open a real store.
- A request's topic is shown as written; list rows use a compact follow-up
  badge.
- Marketing version 1.1, build 4.

### Fixed

- **Data:** imports read JSON arrays as lists, re-import every field a JSON
  export wrote, read UTC-midnight timestamps as the date they name, read
  fee amounts whole or not at all, and never leave a request both open and
  resolved; refunds net out on the request and in exports; CSV cells that
  start like a formula open as text; Markdown tables survive pipes and line
  breaks.
- **Backup:** the open database is backed up as one consistent snapshot
  that is readable on its own, and backups carry the request sort order and
  register auto-sync setting.
- **Requests:** a custom closed status stamps the resolution date; response
  and appeal dates can't predate what they follow; blank notes, milestones,
  tags and titles can't be added; Add Fee reads the whole amount or refuses
  it; Duplicate keeps the FOIA fee category, expedited flag and method; New
  Request leaves the FOIA fee category unset until chosen; every inspector
  edit marks the request as edited; the Delete key asks before deleting.
- **Deadlines:** missed appeal filings count as past due; dates follow the
  Mac's time zone.
- **Security:** App Lock also covers the Settings window and menu commands;
  sandbox access to linked files, the register and the Hub folder is opened
  once and closed when no longer needed.
- **Generator:** Email goes to the agency the letter is addressed to; a
  failed File on Request no longer discards unrelated edits; the preview
  uses the body text style.
- **Search and OCR:** Submitted After/Before filter by whole calendar days;
  text attachments in Windows or UTF-16 encodings get indexed.
- **Directory and sidebar:** archived workspaces can be found and
  unarchived; workspace counts use the standard sidebar badge; the Delete
  key works in agency, contact, template and form lists; agency request
  counts say what they count; portal and reference links open without
  "https://".
- **Appearance and accessibility:** appearance changes apply to every
  window, even with the main window closed; VoiceOver labels for icon-only
  buttons and swatches; ↑/↓ move through ⌘K results.
- **Undo:** undoing a step no longer detaches the request's earlier
  timeline entries and notes; deleting a request, workspace, attachment or
  email after undoable edits no longer intermittently crashes in SwiftData.
- **Build:** `RequestWorkflowService.move` compares workspaces by identity,
  so the project compiles with Xcode 27.1 and the macOS 27 SDK.

### Documentation

- Screenshots (light and dark) in the README, a user guide
  (`Docs/USER-GUIDE.md`), a guide to adding a jurisdiction
  (`Docs/JURISDICTIONS.md`), `CONTRIBUTING.md`, `SECURITY.md`, a pull
  request template, and an architecture document brought up to date.
- README and ARCHITECTURE describe the records register, schema V4, and
  the follow-up policy.
- Release process: `Docs/RELEASING.md`, `Scripts/release.sh`,
  `Scripts/publish.sh`, `Scripts/sparkle-key.sh`.

## 1.0 — 2026-07-06 to 2026-07-09

First complete version. Version 1.0 (build 1) in the project file; the
history below is grouped by area rather than by commit.

### Foundation (2026-07-06 to 2026-07-07)

- Project configured for Swift 6, macOS 15 deployment target, and Swift
  Testing, with default MainActor isolation.
- Domain layer: versioned SwiftData schema, law engine
  (`PublicRecordsLaw` providers), and deadline engine
  (`BusinessDayCalculator`, holiday providers).
- Services: persistence and seeding, attachment storage, Vision and PDFKit
  OCR, `.eml` parsing, template generation, PDF rendering, notifications,
  search, import and export, and on-device Apple Intelligence through
  FoundationModels.
- Composition root (`AppEnvironment`), navigation state, and menu
  commands.
- Interface: navigation shell, ⌘K command palette, app lock, workspaces,
  request management, agency and contact directory, templates and forms,
  generator, dashboard, search, reports, data exchange, and settings.
- Tests for the engines, parsing, seeding, and the workflow service.
- README and architecture guide.
- App icon, accent color, and brand kit.

### Added after the foundation (2026-07-07)

- iCloud and CloudKit capability, with entitlements for the container
  `iCloud.aszeremeta.Custodian`. Sync is opt-in and off by default.
- Document library with Quick Look thumbnails, workspace and kind filters,
  and a jump back to the owning request.
- Moving requests between workspaces at any stage, plus lifecycle polish.
- Full appeals module: venue, denial date, filing deadline, docket, and
  outcome as an `Appeal` entity; GRC and Superior Court (45-day) venues for
  OPRA.
- Lifecycle hardening from a full-codebase review.

### Federal FOIA (2026-07-08)

- Formal V2 versioned schema (six additive FOIA fields).
- `FederalFOIA` provider and federal holiday calendar: 20-working-day
  clock, "unusual circumstances" extension, fee categories, expedited
  processing, and three appeal venues (agency administrative appeal,
  OGIS, federal district court), built from the sourced brief in
  `Docs/FOIA.md`.
- FOIA request generation: seeded templates for the standard request,
  administrative appeal, and fee waiver, with fee-category and expedited
  sections.
- Curated, sourced directory of 31 federal FOIA offices bundled as data
  and imported only through an explicit browser.
- Law-aware request flows: governing-law picker, FOIA section in the
  editor, and a Portal hand-off for portal-only agencies.
- 24 FOIA tests across five suites.
- FOIA documentation.

### Audit wave (2026-07-08)

- Deadline engine: Lincoln's Birthday added to the NJ holiday calendar,
  last-day rule applied to calendar-day windows, statutory weekends pinned
  to Saturday and Sunday regardless of region, and the weekend after a
  Friday deadline reported as past due.
- Data integrity: exports include completion dates, FOIA fields, and
  `uid`; imports de-duplicate by `uid`; notification rebuilds serialize;
  failed OCR persists across launches; EML bodies decode base64 and
  quoted-printable.
- Search: contact hits open the contact; agency and contact search covers
  phone, website, addresses, notes, and parent organization.
- Interface safety: destructive deletes confirm first, export failures
  surface alerts, generated letters paginate onto US Letter pages, and
  appeal drafting picks the venue's own template.

### Backup and restore (2026-07-08)

- Whole-library backup to a single zip (database, attachments, settings,
  manifest) and staged restore applied on the next launch before the store
  opens. Replaced data is kept in a `PreRestore-<timestamp>` folder, a
  failed swap rolls back, and iCloud sync is turned off on restore.

### OPRA 2024 reform and request tools (2026-07-08)

- Statutory extension tracks (P.L. 2024, c. 16): 14 business days for
  redaction, 21 for storage, 14 for commercial requests, plus FOIA's
  unusual-circumstances track. Notice arriving after the original window
  is flagged as deemed-denial evidence.
- Request linter for the new specificity rules (correspondence, camera
  footage, anonymous-request appeal tradeoff, commercial certification).
- Correspondence tripwire for "still interested" checks, scope-narrowing
  demands, and closure threats in incoming `.eml` files and OCR'd letters.
- Exemption ledger (`ExemptionClaim`, schema V3) with OPRA categories and
  FOIA (b)(1)–(b)(9), linked to appeals, with per-exemption win rates on
  the dashboard.
- FOIA fee-waiver template following the DOJ six-factor test, a Special
  Service Charge Challenge template, and a Still-Interested Response
  template.

### Dashboard (2026-07-09)

- Status donut with legend and hover readout, count labels on the
  most-requested agencies chart, monthly volume with hover readout, and
  stat cards with detail captions (next due date, oldest overdue,
  outstanding and waived fees, median response, outcome mix).
- "And N more" footers on Needs Attention and Recently Resolved.
