# Assistant parity

Custodian promises that anything you can do in the app, an assistant connected through MCP can do too, except for a few things that are deliberately yours alone. This page is that promise written out. It is generated from `AssistantParity.swift` by `Scripts/mcp-parity-doc.py`, and a test (`AssistantParityTests`) fails the build when a new button, menu item, toggle or workflow step appears in the app without a matching tool or a reason here.

## App actions and their tools

| Where | What | Assistant tools |
|---|---|---|
| File menu | New request | `create_request` |
| Request editor | Commercial use and expedited processing | `create_request`, `update_request` |
| Request inspector | Edit title, text, agency, law, venue, custodian, confirmation number, reference number, dates, tags | `update_request` |
| Request inspector | Agency received date, filed date correction, last reply | `update_request` |
| Request inspector | Set or clear a manual deadline | `update_request` |
| Request inspector | Stop and restart the statutory clock | `pause_clock`, `resume_clock` |
| Request inspector | Record an interim reply | `record_reply` |
| Request menu | Mark submitted | `set_status` |
| Request menu | Record the agency's response | `record_response` |
| Request menu | Record an extension | `grant_extension` |
| Request menu | Record FOIA tolling | `record_tolling` |
| Request menu | Add a fee | `add_fee`, `mark_fee_paid` |
| Request menu | Link a request to the one it builds on | `link_requests`, `unlink_requests`, `get_request` |
| Request window | Open a linked request | `get_request` |
| File menu | New batch: one request drafted for many agencies | `create_request`, `add_to_batch` |
| Batch page | Read a batch's grid and export its progress | `list_batches`, `get_batch` |
| Batch page | Send the batch's request to more agencies | `create_request`, `add_to_batch` |
| Batch page | Mark every unfiled request in a batch submitted | `get_batch`, `set_status` |
| Batch page | Save a letter for every agency in a batch | `get_batch`, `generate_letter` |
| Request list | Add requests to a batch, or take them out | `add_to_batch`, `remove_from_batch` |
| Batch page and sidebar | Rename a batch or change its note | Not offered. A batch's name and note are the user's own label for the group. Assistants read them with get_batch and name a new batch with add_to_batch. |
| Batch page and sidebar | Remove a batch | Not offered. Removing a batch ungroups every request in it at once. Assistants take requests out one at a time with remove_from_batch, each with its own Undo. |
| Request menu | Release ledger: pages released in full, in part and withheld | `record_release`, `update_release`, `remove_release` |
| Request menu | Log a call, portal message or conversation | `log_contact` |
| Request menu | Log a follow-up sent and when to follow up next | `log_follow_up`, `file_correspondence` |
| Request menu | Start an appeal | `add_appeal` |
| Request menu | Generate a letter | `generate_letter`, `list_templates` |
| Request menu | Draft a follow-up | `generate_letter` |
| Request menu | Email the custodian | Not offered. Custodian never sends anything: the user sends email from their own mail app. Assistants can draft the text with generate_letter. |
| Request menu | Filing helper: form answers, FOIA.gov form and portal | `get_request`, `generate_letter` |
| Request menu | Duplicate | `duplicate_request`, `create_template` |
| Request menu | Archive and unarchive | `archive_request` |
| Request list | Set status of selected requests | `set_status` |
| Request list | Move to a workspace | `move_to_workspace` |
| Request detail | Delete a request | Not offered. Deleting a request removes its history and files for good; assistants archive (archive_request) instead. |
| Request detail | Delete a note, fee, email, exemption or timeline entry | `remove_note`, `remove_fee`, `remove_email`, `remove_exemption`, `remove_timeline_event` |
| Request detail | Add a note, milestone or exemption | `add_note`, `add_milestone`, `add_exemption`, `update_exemption` |
| Request detail | Follow-up date | `set_follow_up` |
| Request menu, request list, menu bar item | Snooze a follow-up | `set_follow_up` |
| Request detail | Appeals: withdraw, delete, record a decision | `update_appeal`, `remove_appeal` |
| Request detail | Open an email's original | Not offered. Opens a file in another app on the user's screen; assistants read its text with get_attachment. |
| Request detail | Attach files and emails | `attach_file`, `file_correspondence`, `begin_upload`, `upload_chunk`, `finish_upload` |
| Attachments | Remove an attachment | `remove_attachment` |
| Attachments | Re-run text recognition | `rerun_text_recognition` |
| Request window | Read an agency's reply for what it would change, and apply what is right | `get_attachment`, `record_reply`, `grant_extension`, `update_request`, `add_fee`, `add_exemption`, `record_release`, `record_response` |
| Request window | Set a reply's suggestions aside | Not offered. The suggestions are the app's own prompt to the person at the window. An assistant reads the reply itself with get_attachment and has nothing to set aside. |
| Attachments | Check a PDF's redactions for hidden text | `check_redactions` |
| Attachments | Open, Quick Look, Show in Finder | Not offered. Shows a file on the user's screen; assistants read documents with get_attachment. |
| Documents | File, confirm or move to the Inbox | `file_document`, `move_attachment`, `list_documents` |
| Documents | New request from a document | `create_request`, `file_document` |
| Documents | Unpack PDF portfolios | `unpack_portfolio` |
| Documents | Go to a document's request | `get_request` |
| Attachments | Rename a document | `rename_attachment` |
| File menu | Import requests or documents | `plan_import`, `import_requests`, `bulk_attach` |
| File menu | Import history: revert an import | Not offered. Reverting an import removes requests and documents in bulk; the user does it from Import History (an assistant's own import can be undone there or in Assistant Activity). |
| File menu | Export requests | `export_requests` |
| Reports | Statistics: headline figures and charts | `get_statistics`, `get_dashboard` |
| Reports | Run a library or saved report, change its columns, grouping, figures, filters, order and chart | `list_reports`, `run_report` |
| Reports | Export or print a report as CSV or PDF | `run_report` |
| Reports | Save, duplicate and change My Reports | `save_report` |
| Reports | Delete a saved report | `remove_report` |
| Dashboard | Overdue and due requests | `get_dashboard`, `list_deadlines`, `search_requests` |
| Menu bar item | Overdue, due this week and follow-ups due at a glance | `get_dashboard`, `list_deadlines`, `search_requests` |
| Search | Search everything | `search_requests` |
| Request list | Filter by status, agency, law, tag, place, date filed, fees and records received | `search_requests`, `run_report` |
| Request list | Save, rename and delete smart lists | Not offered. A smart list is a saved view in the user's own sidebar. Assistants filter with search_requests and keep a reusable list of requests as a saved report (save_report). |
| Agencies | New agency, federal agencies | `create_agency` |
| Agencies | Edit an agency, including the days its offices are closed | `update_agency`, `get_agency`, `list_agencies` |
| Agencies | Delete an agency | `remove_agency` |
| Agencies | New, edit, delete contacts | `create_contact`, `update_contact`, `remove_contact`, `list_contacts` |
| Workspaces | New and edit workspaces | `create_workspace`, `update_workspace`, `list_workspaces` |
| Workspaces | Delete a workspace and its requests | Not offered. Deletes every request in it for good; only the user can. |
| Letters | Templates: new, edit, duplicate, delete | `create_template`, `update_template`, `remove_template`, `list_templates` |
| Agencies | Blank forms on an agency's page: add, rename, move to another agency, delete | `add_form`, `update_form`, `remove_form`, `list_forms` |
| Agencies | Preview or open a blank form | Not offered. Opening a file on screen is the user's. Assistants see which forms an agency has with list_forms. |
| File menu, Request menu, request toolbar | Print a request's case file, document index or fax or certified-mail cover sheet, or save it as a PDF | `get_request` (Printing sends pages to the user's printer or saves a PDF where the user chooses. An assistant reads the same record with get_request.) |
| Documents | Print a filed document with page stamps and page IDs | Not offered. Stamping prints a copy on the user's printer or saves it where the user chooses; the filed original is never changed. |
| Settings → Printing | Letterhead, logo, sender block, header and footer, page numbers, date stamp, confidentiality banner, watermark, page IDs, paper, margins, font, case-file contents and private-note redaction | Not offered. How the user's printouts look, and what of their notes and tags may leave the Mac on paper, is the user's own choice. |
| Print dialog | Change confidentiality, watermark, page IDs, sections and paper for one print | Not offered. The print dialog is the user's own, on their Mac. |
| Settings → General, Requester, Requests, Notifications, Storage | Everyday settings | `get_settings`, `update_settings` |
| Settings → Requester | Other addresses that are mine, and rechecking saved mail as sent or received | `update_settings`, `recompute_email_direction` |
| Settings → Requests | Add, edit, delete statuses | `list_statuses`, `create_status`, `update_status`, `remove_status` |
| Settings → Notifications | Reschedule notifications | `update_settings` (Maintenance with no data in it; every assistant change already reschedules reminders.) |
| Settings → Notifications | Let macOS show notifications | Not offered. macOS asks the user, and only the user can answer. |
| Request menu | Verify files against their fingerprints and the timeline against its seals | `verify_integrity` |
| Request menu | Evidence packages | Not offered. The package is written where the user chooses, and its passphrase is the user's. |
| Request menu | Appeal packets | Not offered. The packet is a PDF written where the user chooses. Assistants read the same record with get_request and run_report. |
| Documents | Clean copies and fingerprints | Not offered. The clean copy is written where the user chooses, and the fingerprint goes to the user's clipboard. |
| Settings → Backup | Back up and restore | Not offered. Backups are written where the user chooses, and restoring replaces the whole library. |
| Settings → Agencies | Refresh the federal directory from FOIA.gov | Not offered. Going online and storing an API key in the Keychain are the user's decisions. |
| Settings → Privacy & Security | App lock | Not offered. Security settings are the user's alone. |
| Settings → Assistants | Assistant access | Not offered. Assistants can never change their own access. |
| Custodian menu | Updates | Not offered. Installing software is the user's decision. |
| Help menu | Setup Assistant | `update_settings`, `import_requests`, `bulk_attach`, `create_workspace` |
| App | Quit, and the launch prompt to finish an interrupted import | Not offered. Controls the app itself. |

## Every tool

Read tools work in any access mode. Write tools need write access, are logged in Assistant Activity and can be undone with `undo_change` (or Undo in the app) unless noted. Transfer tools move a large file in pieces for a later write; they need write access but change nothing by themselves.

| Tool | Kind | What it does |
|---|---|---|
| `list_batches` | read | List batches |
| `get_batch` | read | Read a batch |
| `add_to_batch` | write | Add a request to a batch |
| `remove_from_batch` | write | Take a request out of its batch |
| `recompute_email_direction` | write | Recheck sent and received mail |
| `create_agency` | write | Add an agency |
| `update_agency` | write | Edit an agency |
| `remove_agency` | write | Remove an agency |
| `create_contact` | write | Add a contact |
| `update_contact` | write | Edit a contact |
| `remove_contact` | write | Remove a contact |
| `create_workspace` | write | Add a workspace |
| `update_workspace` | write | Edit a workspace |
| `list_statuses` | read | List statuses |
| `create_status` | write | Add a status |
| `update_status` | write | Edit a status |
| `remove_status` | write | Remove a status |
| `list_templates` | read | List letter templates |
| `create_template` | write | Add a letter template |
| `update_template` | write | Edit a letter template |
| `remove_template` | write | Remove a letter template |
| `generate_letter` | read | Generate a letter |
| `list_forms` | read | List blank forms |
| `add_form` | write | Add a blank form |
| `update_form` | write | Edit a blank form |
| `remove_form` | write | Remove a blank form |
| `list_documents` | read | List documents to review |
| `file_document` | write | File a document |
| `rerun_text_recognition` | write | Re-run text recognition |
| `check_redactions` | read | Check a PDF's redactions |
| `verify_integrity` | read | Verify a request's files and timeline |
| `unpack_portfolio` | write | Unpack a PDF portfolio |
| `export_requests` | read | Export requests |
| `link_requests` | write | Link two requests |
| `unlink_requests` | write | Remove a link between requests |
| `record_release` | write | Record released pages |
| `update_release` | write | Correct a release ledger line |
| `remove_release` | write | Remove a release ledger line |
| `log_contact` | write | Log a call or conversation |
| `log_follow_up` | write | Log a follow-up sent |
| `remove_attachment` | write | Remove a document |
| `remove_email` | write | Remove an email |
| `remove_note` | write | Remove a note |
| `remove_fee` | write | Remove a fee entry |
| `remove_timeline_event` | write | Remove a timeline entry |
| `rename_attachment` | write | Rename a document |
| `move_attachment` | write | Move a document to another request |
| `record_reply` | write | Record an interim reply |
| `record_tolling` | write | Record FOIA tolling |
| `pause_clock` | write | Stop the statutory clock |
| `resume_clock` | write | Restart the statutory clock |
| `add_appeal` | write | Start an appeal |
| `update_appeal` | write | Update an appeal |
| `remove_appeal` | write | Remove an appeal |
| `add_exemption` | write | Record a claimed exemption |
| `update_exemption` | write | Record an exemption's outcome |
| `remove_exemption` | write | Remove a claimed exemption |
| `duplicate_request` | write | Duplicate a request |
| `list_reports` | read | List reports |
| `run_report` | read | Run a report |
| `get_statistics` | read | Get statistics |
| `save_report` | write | Save a report |
| `remove_report` | write | Remove a saved report |
| `get_settings` | read | Get settings |
| `update_settings` | write | Change settings |
| `list_workspaces` | read | List workspaces |
| `search_requests` | read | Search requests |
| `get_request` | read | Get a request |
| `get_dashboard` | read | Get the dashboard |
| `list_deadlines` | read | List deadlines |
| `list_agencies` | read | List agencies |
| `get_agency` | read | Get an agency |
| `list_contacts` | read | List contacts |
| `get_attachment` | read | Read a document |
| `find_duplicates` | read | Find duplicate requests |
| `plan_import` | read | Plan an import |
| `create_request` | write | Create a request |
| `update_request` | write | Update a request |
| `set_status` | write | Set a request's status |
| `record_response` | write | Record an agency response |
| `add_milestone` | write | Add a timeline milestone |
| `add_fee` | write | Add a fee |
| `mark_fee_paid` | write | Record a fee as paid |
| `grant_extension` | write | Record an extension |
| `set_follow_up` | write | Set a follow-up date |
| `add_note` | write | Add a note |
| `attach_file` | write | Attach a file |
| `file_correspondence` | write | File an email |
| `move_to_workspace` | write | Move to a workspace |
| `archive_request` | write | Archive a request |
| `import_requests` | write | Import requests |
| `bulk_attach` | write | Import documents |
| `begin_upload` | transfer | Start an upload |
| `upload_chunk` | transfer | Send part of an upload |
| `finish_upload` | transfer | Finish an upload |
| `cancel_upload` | transfer | Cancel an upload |
| `undo_change` | write | Undo an earlier assistant change |
