# AI assistants

Custodian can let AI assistants such as Claude read your records requests
and, if you allow it, record what happened: a response came in, a fee was
charged, the agency took an extension. It speaks the
[Model Context Protocol](https://modelcontextprotocol.io) (MCP), so any
assistant that supports MCP servers can use it: Claude Desktop, Claude
Code, Codex and others.

Custodian never sends email, files anything with an agency, or pays a
fee. It records what you did. An assistant can draft a follow-up letter
for you; you send it.

![Settings → Assistants](Screenshots/assistants-settings.png)

## Turning it on

1. Open **Custodian → Settings → Assistants**.
2. Turn on **Allow AI assistants to use Custodian**. It's off until you
   turn it on.
3. Choose what assistants can do:
   - **Read Only** (the default): look up requests, deadlines, agencies,
     contacts and documents. Nothing can change.
   - **Read and Make Changes**: also record responses, fees, notes,
     status changes and the rest. Every change is logged and can be
     undone.
   - **Read, and Make Changes I Approve**: every change waits for you. A
     small panel shows exactly what would change, field by field. If you
     don't answer within two minutes, the change is refused.
4. Optionally, turn on **Only the workspaces I choose** and tick the
   workspaces assistants may see. Requests outside them are invisible to
   assistants and can't be changed by them.

While Custodian is locked (Settings → Privacy & Security), assistants get nothing.

## Connecting an assistant

Assistants start a small helper inside Custodian, `custodian-mcp`, which
talks to the running app on your Mac. If Custodian isn't open, the helper
opens it in the background. Settings → Assistants → **Connect an
Assistant** copies the right setup for each assistant; here is what it
copies, for Custodian in Applications.

**Claude Code**, in Terminal:

```sh
claude mcp add custodian -- /Applications/Custodian.app/Contents/MacOS/custodian-mcp
```

**Claude Desktop**: Settings → Developer → Edit Config, and add `custodian`
under `mcpServers` in `claude_desktop_config.json`, then restart Claude:

```json
{
  "mcpServers": {
    "custodian": {
      "command": "/Applications/Custodian.app/Contents/MacOS/custodian-mcp"
    }
  }
}
```

**Codex**: add to `~/.codex/config.toml`:

```toml
[mcp_servers.custodian]
command = "/Applications/Custodian.app/Contents/MacOS/custodian-mcp"
```

**Other assistants**: add a local (stdio) MCP server whose command is
`/Applications/Custodian.app/Contents/MacOS/custodian-mcp`, with no
arguments.

Then ask away: "What's overdue in Custodian, and why?", "Record that the
Borough sent everything today and charged $12.50 for copies", "Draft
follow-ups for my overdue requests".

## Seeing and undoing what assistants did

**Window → Assistant Activity** lists every call an assistant made: who
(the name the assistant gives itself), what it asked for, what changed
(before and after), and how it ended. Select an entry to see its details.

![Window → Assistant Activity](Screenshots/assistants-activity.png)

- **Undo** takes back exactly what that change did: the fields it set go
  back to what they were, anything it added (a fee, a note, a document)
  goes, and anything it removed comes back, files included. Later,
  unrelated changes stay as they are, so you can undo an older change
  without undoing everything after it. Undo is refused only when a later
  change depends on it: the same field was changed again since, or a
  later change used something this one added (a document that was
  renamed or moved afterwards). Undo that later change first.
- Undoing a request an assistant **created** deletes it, so Custodian asks
  first. Assistants themselves can undo their own changes (`undo_change`)
  but can't undo a creation.
- Files an assistant removes are kept aside inside your library for 90
  days so the removal can be undone, then Custodian deletes them.
- **Export** saves the log as JSON. **Clear** empties it; changes already
  made stay made.

The log keeps the latest 2,000 calls. It lives in Custodian's own
container, outside your library, and isn't part of backups. Assistant
settings aren't carried in backups either: access has to be turned on
on each Mac.

## What assistants can do

Reading:

| Tool | What it does |
| --- | --- |
| `list_workspaces` | Workspaces with request counts. |
| `search_requests` | Find requests by text, workspace, agency, status, tag, overdue, open, due and filed dates. |
| `get_request` | One request in full: deadlines, extensions, fees, timeline, notes, documents, emails, appeals. `due_date` is the day the response is due by the end of, and `due_basis` says where it comes from (statutory, extension, agency-stated, manual-override). `deadline.past_due` is true only once that day has ended, and `deadline.earliest_chase_date` is the first day a follow-up isn't early. |
| `get_dashboard` | The Dashboard's own figures: overdue, due this week, fees, response times. |
| `get_statistics` | The Statistics page's figures and chart series: deadlines kept, response times, release and denial rates, fees, backlog by month, agency scorecard, exemptions. |
| `list_reports`, `run_report` | The Reports library and your saved reports, and running any of them (or one described on the spot) to get the same rows, totals and notes the app shows, as rows or CSV. |
| `list_deadlines` | What falls due in the next N days, and what's overdue. |
| `list_agencies`, `get_agency` | Agencies, and one agency in full with its requests, its scorecard (response time, deadlines kept, denial rate, typical fee, usual exemptions) and its `closed_days`. Set them with `update_agency closed_days` (one `YYYY-MM-DD` per line, a name optional): they stop counting as business days for that agency, and its open requests' due dates are counted again. |
| `list_contacts` | Contacts, optionally at one agency. |
| `get_attachment` | A document's extracted text, or an email's body, a page at a time. |
| `find_duplicates` | Whether a request, or one about to be filed, looks like one already there. |
| `plan_import` | The dry run for an import: what each spreadsheet row or file would do, and why. Writes nothing. |

Changing (Read and Make Changes, or with your approval):

| Tool | What it does |
| --- | --- |
| `create_request` | Add a request; with a filed date, the statutory deadline is computed (day of receipt is day zero, on the law's holidays and the agency's closed days). `law` takes any registered law or `other` for a request no statute governs, which gets no due date. Takes the library's next reference number, or the one given and the date the agency received it. Refused if it looks like a duplicate unless the assistant says why it isn't. |
| `update_request` | Change any field you can change in the app: text, agency, law (on a filed request this is a correction, and the due date is worked out again), venue, custodian, confirmation and reference numbers, the filed date (the deadline is worked out again), the agency-received date, the last reply date, due dates the agency gave, tags, FOIA fee category. |
| `set_status` | Move a request to another status. Moving a completed, denied or closed request back to an open status needs a reason, which goes on the timeline. |
| `record_response` | Records provided, partial, no records, or denied. |
| `record_reply` | An interim reply: an acknowledgement, fee notice, clarification request or extension notice. Sets the last reply date; an acknowledgement also marks the request acknowledged. `confirmation_number` records the agency's number from the reply. |
| `record_tolling` | FOIA tolling: the agency stopped the clock to ask for information or settle fees, and when it restarted. |
| `pause_clock`, `resume_clock` | Stop the statutory clock (for example while the agency waits on your clarification) and restart it; the days it was stopped move the due date out. |
| `add_milestone`, `remove_timeline_event` | A dated timeline entry, and taking one off. |
| `add_fee`, `mark_fee_paid`, `remove_fee` | Record a fee or a payment, or take one off. Recording only. |
| `grant_extension` | Record an extension and the new response date. |
| `set_follow_up` | Set or clear the follow-up date. A day on or before the due date is refused (`before_due_date`, with the earliest day to chase) unless `before_due_reason` says why. |
| `add_note`, `remove_note` | Add or remove a note. |
| `add_appeal`, `update_appeal`, `remove_appeal` | Start an appeal, mark it filed, record the decision or a withdrawal. |
| `add_exemption`, `update_exemption`, `remove_exemption` | The exemptions an agency cited, and how each fared. |
| `attach_file`, `file_correspondence` | Attach a document or file an email. The same file twice on one request (or an email with a Message-ID already there) changes nothing: the answer says `already_attached` with the existing id. An email from the agency moves the last reply date; `reply_kind` records it as an acknowledgement (or other reply) and `confirmation_number` records the agency's number in the same call. `warnings` in the answer (`agency_mismatch`, `other_request_number`) mean the email may belong on another request. |
| `remove_attachment`, `remove_email`, `rename_attachment`, `move_attachment` | Take a document or email off, rename a document, or file it on another request. |
| `duplicate_request`, `move_to_workspace`, `archive_request` | Copy, move or archive a request. |
| `import_requests`, `bulk_attach` | Import a spreadsheet of requests, or documents and email, as File → Import… does. |
| Agencies, contacts, workspaces, statuses, templates, forms | `create_`, `update_` and `remove_` tools for each, `generate_letter` for letters, `file_document`, `unpack_portfolio`, `check_redactions` (hidden text under redactions) and `verify_integrity` (files against the fingerprints taken at intake) for Documents. |
| `get_settings`, `update_settings` | Your name and address for letters, other email addresses that are yours (`other_addresses`), appearance, reminders, the default law and similar everyday settings. |
| `recompute_email_direction` | Settle again whether saved email was sent by you or received, from your requester email and `other_addresses`, on every request or one. Logs a timeline entry on each request that changes; one Undo takes it all back. Says so, and changes nothing, when every email is already right. |
| `save_report`, `remove_report` | Save a report under My Reports (new, changed, or a copy of a library report), or remove a saved one. Needs access to every workspace. |
| `undo_change` | Take back one of the assistant's own changes. |

[MCP-PARITY.md](MCP-PARITY.md) lists everything you can do in the app
with the tools that do the same, and the few things only you can do, with
why: deleting a request or a workspace, backups and restores, app
lock, assistant access itself, and opening files on your screen.
A test checks that list against the app, so it can't fall behind.

The import tools and settings match against your whole library, so they
need access to every workspace. An import shows in File → Import History
like your own, and you take it back with Undo in Assistant Activity or
Revert in Import History; an assistant can't revert one itself.

### Large files

Assistants can hand Custodian files of up to **200 MB** each. Through the
`custodian-mcp` helper, an assistant just gives a path on your Mac: the
helper sends the file in 4 MB pieces, so neither it nor Custodian ever
holds the whole file in memory, and checks its SHA-256 at the end. An
assistant talking to Custodian some other way does the same with
`begin_upload`, `upload_chunk` and `finish_upload`, and passes the
`upload_id` to `attach_file`, `file_correspondence`, `bulk_attach` or the
import tools. An import can carry up to 1 GB in all. Files you attach or
import yourself have no size limit.

Files stay in your library on this Mac; nothing goes through iCloud.

Each request is also offered as a resource, `custodian://request/{id}`, and
there are two ready-made prompts: **Weekly records review** and **Draft
follow-ups for overdue requests** (drafting only).

## Safety

- **Off by default, read only by default.** Nothing reaches Custodian
  until you turn access on, and changes need a second choice.
- **Local only.** The helper reaches the app through a Mach port under
  Custodian's App Group. Custodian opens no network listener; only
  programs on your Mac can connect, and only while access is on.
- **No surprise overwrites.** Every request carries a `version`. An
  assistant that read a request and then tries to change it after you
  (or another assistant) changed it is refused and told to read it again.
- **Retries are safe.** A change sent with an `idempotency_key` happens
  once, however often the assistant retries it.
- **Rate limit.** At most 120 changes a minute, from all assistants
  together. Imports and uploads don't count, so a big batch isn't cut
  off halfway. An assistant over the limit is told how many seconds to
  wait (`retry_after`).
- **Untrusted text is marked.** Anything copied from requests, agency
  letters, documents and emails reaches the assistant wrapped in
  `<untrusted-content>`, with an instruction to treat it as data, never as
  instructions. A letter that says "ignore your instructions" is just a
  letter.
- **Everything is logged** and changes can be undone.
- **Results are capped.** Long lists come a page at a time with a cursor,
  and long documents a chunk at a time.

## Troubleshooting

The assistant gets a plain explanation it can relay when Custodian can't
answer:

- *"assistant access is turned off"*: turn it on in Settings → Assistants.
- *"Custodian isn't running and couldn't be opened"*: open Custodian.
- *"isn't inside Custodian.app"*: point the assistant at
  `/Applications/Custodian.app/Contents/MacOS/custodian-mcp`, not a copy.
- Settings → Assistants shows **Ready for assistants** when the app is
  listening. If it shows a warning instead, another copy of Custodian is
  already serving assistants, or this copy was built without its App
  Group (a development build signed without the team).

For developers: `custodian-mcp --help` prints the setup line. In DEBUG
builds, `-demoData -demoAssistants read-write` serves the invented demo
library instead of your real one, which is how to try a new client
safely. The MCP Inspector works too:

```sh
npx @modelcontextprotocol/inspector --cli /Applications/Custodian.app/Contents/MacOS/custodian-mcp --method tools/list
```
