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

While Custodian is locked (Settings → Security), assistants get nothing.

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

- **Undo** puts the request back exactly as it was before that change and
  removes anything the change added (a fee, a note, a timeline entry). If
  the request has changed since, Undo is refused rather than overwrite the
  later change; undo the later change first.
- Undoing a request an assistant **created** deletes it, so Custodian asks
  first. Assistants themselves can undo their own changes (`undo_change`)
  but can't undo a creation: assistants never delete anything.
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
| `get_request` | One request in full: deadlines, extensions, fees, timeline, notes, documents, emails, appeals. |
| `get_dashboard` | The Dashboard's own figures: overdue, due this week, fees, response times. |
| `list_deadlines` | What falls due in the next N days, and what's overdue. |
| `list_agencies`, `get_agency` | Agencies, and one agency in full with its requests. |
| `list_contacts` | Contacts, optionally at one agency. |
| `get_attachment` | A document's extracted text, or an email's body, a page at a time. |
| `find_duplicates` | Whether a request, or one about to be filed, looks like one already there. |
| `plan_import` | The dry run for an import: what each spreadsheet row or file would do, and why. Writes nothing. |

Changing (Read and Make Changes, or with your approval):

| Tool | What it does |
| --- | --- |
| `create_request` | Add a request; with a filed date, the statutory deadline is computed. Refused if it looks like a duplicate unless the assistant says why it isn't. |
| `update_request` | Change descriptive fields: text, confirmation number, custodian, due dates the agency gave, tags. |
| `set_status` | Move a request to another status. |
| `record_response` | Records provided, partial, no records, or denied. |
| `add_milestone` | A dated timeline entry ("Phone call with clerk"). |
| `add_fee`, `mark_fee_paid` | Record a fee or a payment. Recording only. |
| `grant_extension` | Record an extension and the new response date. |
| `set_follow_up` | Set or clear the follow-up date. |
| `add_note` | Add a note. |
| `attach_file` | Attach a document from a path on your Mac (the helper reads it, so the assistant needs access to it) or from its bytes. |
| `file_correspondence` | File an email (.eml file or raw message). |
| `move_to_workspace` | Move a request between workspaces. |
| `archive_request` | Archive or unarchive. |
| `import_requests` | Import a spreadsheet of requests, as File → Import… does. |
| `bulk_attach` | Import documents and email, each filed on the request it belongs to; anything uncertain is marked Needs Review or left in the Inbox for you. |
| `undo_change` | Take back one of the assistant's own changes. |

There is no delete tool. The three import tools match against your whole
library, so they need access to every workspace. An import shows in File →
Import History like your own, and you take it back with Undo in Assistant
Activity or Revert in Import History; an assistant can't revert one itself.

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
- **Rate limit.** At most 60 changes a minute, from all assistants
  together.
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
